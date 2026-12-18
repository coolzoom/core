#include "NetCoreExt.h"
#include "NetCoreCrates.h"
#include "Player.h"
#include "Totem.h"
#include "WorldSession.h"
#include "WorldPacket.h"
#include "ThreatManager.h"
#include "HostileRefManager.h"
#include "Database/DatabaseEnv.h"
#include "Log.h"

namespace NetCore
{
    // Checked once before accepting logins. Stock databases can still serve item-backed balances.
    static bool currencyStore = false;
    static bool dailyStore = false;
    static std::map<std::pair<uint32, uint32>, VendorCost> vendorCosts;

    void InitializeCurrencyStore()
    {
        currencyStore = bool(CharacterDatabase.Query(
            "SELECT 1 FROM information_schema.tables WHERE table_schema = DATABASE() "
            "AND table_name = 'character_netcore_currency'"));
        sLog.Out(LOG_BASIC, LOG_LVL_MINIMAL, "NetCore currencies: Darkmoon tickets from bags, honor ledger %s",
            currencyStore ? "enabled" : "not installed (sql/custom/netcore_currency.sql)");
        dailyStore = currencyStore && bool(CharacterDatabase.Query(
            "SELECT 1 FROM information_schema.tables WHERE table_schema = DATABASE() "
            "AND table_name = 'character_netcore_daily'"));
        sLog.Out(LOG_BASIC, LOG_LVL_MINIMAL, "NetCore daily dungeon currency: %s",
            dailyStore ? "enabled" : "not installed (sql/custom/netcore_currency.sql)");

        InitializeCrates();
        vendorCosts.clear();
        if (!WorldDatabase.Query("SELECT 1 FROM information_schema.tables WHERE table_schema = DATABASE() "
                                 "AND table_name = 'netcore_vendor_cost'"))
            return;
        if (auto rows = WorldDatabase.Query("SELECT entry,item,currency,price FROM netcore_vendor_cost"))
        {
            do
            {
                Field* row = rows->Fetch();
                uint32 const id = row[2].GetUInt32();
                uint32 const price = row[3].GetUInt32();
                // Only spendable balances. A purchase can request up to 255 lots.
                if (!price || price > 0x7fffffffu / 255 ||
                    !(id == DARKMOON_TICKET_CURRENCY || (currencyStore && (id == HONOR_CURRENCY || id == MERCHANT_FAVOR)) ||
                      (dailyStore && id == UNDERMINE_REAL)))
                    continue;
                vendorCosts[{row[0].GetUInt32(), row[1].GetUInt32()}] = {price, 0, 0, id};
            } while (rows->NextRow());
        }
        sLog.Out(LOG_BASIC, LOG_LVL_MINIMAL, "NetCore currency vendor prices: %u", uint32(vendorCosts.size()));
    }

    bool HasCurrencyStore()
    {
        return currencyStore;
    }

    bool HasDailyStore() { return dailyStore; }

    void Wallet::Load(std::unique_ptr<QueryResult> rows, std::unique_ptr<QueryResult> daily)
    {
        balances.clear();
        claimed.clear();
        changed.clear();
        newClaims.clear();
        if (rows)
        {
            do
            {
                Field* fields = rows->Fetch();
                uint32 const id = fields[0].GetUInt32();
                uint32 const value = fields[1].GetUInt32();
                if (id == HONOR_CURRENCY || id == MERCHANT_FAVOR || id == UNDERMINE_REAL)
                    balances[id] = std::min(value, id == HONOR_CURRENCY ? HONOR_CAP : id == UNDERMINE_REAL ? REAL_CAP : 0x7fffffffu);
            } while (rows->NextRow());
        }
        if (daily)
        {
            do
            {
                Field* fields = daily->Fetch();
                claimed[fields[0].GetUInt32()] = fields[1].GetUInt32();
            } while (daily->NextRow());
        }
    }

    // Called inside the same GUID-serialized transaction as inventory or the full character save.
    void Wallet::Save(uint32 guid)
    {
        for (uint32 id : changed)
            CharacterDatabase.PExecute("INSERT INTO character_netcore_currency (guid,currency,quantity) "
                "VALUES (%u,%u,%u) ON DUPLICATE KEY UPDATE quantity=%u", guid, id, balances[id], balances[id]);
        for (uint32 boss : newClaims)
            CharacterDatabase.PExecute("INSERT INTO character_netcore_daily (guid,boss,claim_day) "
                "VALUES (%u,%u,%u) ON DUPLICATE KEY UPDATE claim_day=%u", guid, boss, claimed[boss], claimed[boss]);
        changed.clear();
        newClaims.clear();
    }

    uint32 Wallet::Balance(uint32 id) const
    {
        auto it = balances.find(id);
        return it == balances.end() ? 0 : it->second;
    }

    void Wallet::Credit(uint32 id, uint32 amount, uint32 cap)
    {
        if (!currencyStore || !amount || Balance(id) >= cap)
            return;
        uint32& value = balances[id];
        value += std::min(amount, cap - value);
        changed.insert(id);
    }

    void Wallet::AddHonor(float cp)
    {
        if (std::isfinite(cp) && cp > 0)
            Credit(HONOR_CURRENCY, uint32(std::min(cp, float(HONOR_CAP))), HONOR_CAP);
    }

    void Wallet::Spend(uint32 currency, uint32 amount)
    {
        MANGOS_ASSERT(amount <= Balance(currency));
        balances[currency] -= amount;
        changed.insert(currency);
    }

    uint32 CrateReward(uint32 quest, uint32 item, uint32 count)
    {
        // Haradon already owns 91899..91908. Accept either numbering only with the
        // corresponding sealed crate. Five grades, then the five double-value grades.
        if (count != 1 || item < 248765 || item > 248774)
            return 0;
        uint32 const index = item - 248765;
        if (quest != 91899 + index && quest != 59140 + index)
            return 0;
        return (index % 5 + 1) * (index < 5 ? 5 : 10);
    }

    void Wallet::RewardQuest(uint32 quest, uint32 item, uint32 count)
    {
        Credit(MERCHANT_FAVOR, CrateReward(quest, item, count), 0x7fffffffu);
    }

    void Wallet::LootBoss(uint32 entry, uint32 day)
    {
        if (!dailyStore || Balance(UNDERMINE_REAL) >= REAL_CAP)
            return;
        // Forever 2026_11_29_50, daily boss tracking rows that exist in the 1.12 dungeons.
        static std::set<uint32> const bosses = {
            1853, 5709, 5710, 5711, 5712, 5713, 5714, 5715, 5716, 5717, 5719, 5720, 5721, 5722,
            8443, 8580, 8983, 9017, 9019, 9033, 9156, 9196, 9236, 9237, 9502, 9537, 9568, 9816,
            9938, 10220, 10268, 10363, 10429, 10430, 10432, 10433, 10435, 10436, 10437, 10438,
            10439, 10440, 10502, 10503, 10504, 10505, 10506, 10507, 10508, 10516, 10584, 10596,
            10808, 10811, 10813, 10901, 10997, 11032, 11058, 11143, 11261, 11486, 11487, 11488,
            11489, 11490, 11492, 11496, 11501, 11622, 13280, 14327, 14354, 14684, 14690, 14695
        };
        if (!bosses.count(entry) || claimed[entry] >= day)
            return;
        claimed[entry] = day;
        newClaims.insert(entry);
        Credit(UNDERMINE_REAL, 1, REAL_CAP);
    }

    VendorCost GetVendorCost(uint32 version, uint32 vendor, ItemPrototype const& item, uint32 flags)
    {
        if (flags & VENDOR_ITEM_FLAG_NETCORE_COST)
        {
            if (version < MULTI_CURRENCY_VERSION || item.ItemId == DARKMOON_TICKET_ITEM ||
                (item.ItemId == FORGED_RECEIPT && (version < CRATE_VERSION || !HasCrates())))
                return {};
            auto const it = vendorCosts.find({vendor, item.ItemId});
            return it == vendorCosts.end() ? VendorCost{} : it->second;
        }
        if (version < VENDOR_VERSION || !currencyStore || !item.RequiredHonorRank || item.BuyCount != 1)
            return {};

        // ItemExtendedCost 11594, corresponding rank 14 two-handed weapons in 1.12.
        if (version >= MULTI_CURRENCY_VERSION && (vendor == 12782 || vendor == 14581) &&
            item.InventoryType == INVTYPE_2HWEAPON && item.Quality == ITEM_QUALITY_EPIC && item.RequiredHonorRank == 18)
            return {22500, 20560, 20};
        if (vendor != 12792 && vendor != 12777)
            return {};
        // ItemExtendedCost 11584-92 (upgrade tokens) and 11575-82 (elite armor),
        // mapped to the 1.12 rare and epic equivalents by slot. Darkspear marks don't exist in 1.12.
        if (item.Quality == ITEM_QUALITY_RARE)
        {
            switch (item.InventoryType)
            {
                case INVTYPE_HEAD: case INVTYPE_CHEST: case INVTYPE_ROBE: case INVTYPE_LEGS: return {2650};
                case INVTYPE_SHOULDERS: case INVTYPE_HANDS: return {2250};
                case INVTYPE_FEET: return {1500};
            }
        }
        if (item.Quality == ITEM_QUALITY_EPIC)
        {
            switch (item.InventoryType)
            {
                case INVTYPE_HEAD: return {9000, 20560, 15};
                case INVTYPE_SHOULDERS: return {6350, 20559, 10};
                case INVTYPE_CHEST: case INVTYPE_ROBE: return {9350, 20559, 15};
                case INVTYPE_HANDS: return {7500, 20558, 10};
                case INVTYPE_LEGS: return {9000, 20558, 15};
            }
        }
        return {};
    }

    void UpdateThreat(Player* player, uint32 diff)
    {
        WorldSession* session = player->GetSession();
        if (!session || !session->NetCoreVersion())
            return;
        uint32& timer = session->NetCoreThreatTimer();
        timer += diff;
        if (timer < THREAT_UPDATE_INTERVAL)
            return;
        timer = 0;
#if SUPPORTED_CLIENT_BUILD > CLIENT_BUILD_1_11_2
        session->SendNetCoreCurrencies(false);
#endif

        auto& sent = session->NetCoreThreatSent();
        std::unordered_map<uint64, uint32> now;
        // Units with the player on their threat list: whoever references it, plus its attackers and its victim
        // (the reference list alone misses a mob the player hits before it has threat on anyone else).
        std::vector<Unit*> haters;
        for (HostileReference* ref = player->GetHostileRefManager().getFirst(); ref; ref = ref->next())
            if (ThreatManager* manager = ref->getSource())
                haters.push_back(manager->getOwner());
        for (Unit* attacker : player->GetAttackers())
            haters.push_back(attacker);
        haters.push_back(player->GetVictim());
        for (Unit* hater : haters)
        {
            if (!hater || !hater->IsInWorld() || !hater->CanHaveThreatList() || hater->GetThreatManager().isThreatListEmpty())
                continue;
            ThreatManager* manager = &hater->GetThreatManager();
            uint64 key = hater->GetObjectGuid().GetRawValue();
            if (now.count(key))
                continue;

            ThreatList const& list = manager->getThreatList();
            uint32 count = std::min<uint32>(list.size(), MAX_THREAT_ENTRIES);
            uint32 hash = 2166136261u;
            WorldPacket data(SMSG_NETCORE_THREAT_UPDATE, 8 + 4 + count * 12);
            data << hater->GetPackGUID();
            data << count;
            uint32 written = 0;
            for (HostileReference* entry : list)
            {
                if (written++ == count)
                    break;
                uint32 threat = uint32(std::max(0.0f, entry->getThreat()) * 100.0f);
                data << entry->getUnitGuid().WriteAsPacked();
                data << threat;
                hash = (hash ^ uint32(entry->getUnitGuid().GetRawValue())) * 16777619u;
                hash = (hash ^ threat) * 16777619u;
            }
            now[key] = hash | 1;
            auto previous = sent.find(key);
            if (previous == sent.end() || previous->second != (hash | 1))
                session->SendPacket(&data);
        }
        for (auto const& entry : sent)
        {
            if (now.count(entry.first))
                continue;
            WorldPacket data(SMSG_NETCORE_THREAT_CLEAR, 9);
            data << ObjectGuid(entry.first).WriteAsPacked();
            session->SendPacket(&data);
        }
        sent.swap(now);
    }

    void SendTotem(Unit* owner, uint8 slot, Totem const* totem)
    {
        Player* player = owner ? owner->ToPlayer() : nullptr;
        WorldSession* session = player ? player->GetSession() : nullptr;
        if (!session || !session->NetCoreVersion())
            return;
        WorldPacket data(SMSG_NETCORE_TOTEM_UPDATE, 1 + 8 + 4 + 4);
        data << slot;
        data << (totem ? totem->GetObjectGuid().GetRawValue() : uint64(0));
        data << (totem ? totem->GetTotemDuration() : uint32(0));
        data << (totem ? totem->GetSpell() : uint32(0));
        session->SendPacket(&data);
    }
}

void WorldSession::HandleNetCoreHelloOpcode(WorldPackets::NetCore::Hello const& packet)
{
    if (packet.magic != WorldPackets::NetCore::Hello::HELLO_MAGIC || !packet.version)
        return;
    m_netcoreVersion = std::min(packet.version, NetCore::EXTENSION_VERSION);
    m_netcoreThreatSent.clear();
    WorldPacket reply(SMSG_NETCORE_HELLO, 4);
    reply << m_netcoreVersion;
    if (m_netcoreVersion >= NetCore::CRATE_VERSION)
        NetCore::WriteCrates(reply);
    SendPacket(&reply);
    SendNetCoreCurrencies(true);
    // Totems already down when the client announced itself (a /reload) are resent so its totem bar fills.
    if (Player* player = GetPlayer())
        for (uint8 slot = 0; slot < MAX_TOTEM_SLOT; ++slot)
            if (Totem* totem = player->GetTotem(TotemSlot(slot)))
                NetCore::SendTotem(player, slot, totem);
}

void WorldSession::SendNetCoreCurrencies(bool force)
{
    Player* player = GetPlayer();
    if (m_netcoreVersion < NetCore::CURRENCY_VERSION || !player)
        return;

    // Match what a vendor can take from this player's bags. Banked and mailed tickets aren't spendable.
    uint32 const tickets = player->GetItemCount(NetCore::DARKMOON_TICKET_ITEM);
    auto const& wallet = player->GetCurrencyWallet();
    std::array<uint32, 6> values = { tickets, wallet.Balance(NetCore::HONOR_CURRENCY) };
    if (m_netcoreVersion >= NetCore::VENDOR_VERSION)
    {
        auto const& mgr = player->GetHonorMgr();
        uint32 const rank = mgr.GetRank().rank;
        float const rp = mgr.GetRankPoints();
        values[2] = std::isfinite(rp) && rp > 0 ? uint32(std::min(rp, 65000.0f)) : 0u;
        values[3] = rank > 4 ? std::min(rank - 4, 14u) : 0u;
        values[4] = wallet.Balance(NetCore::MERCHANT_FAVOR);
        if (NetCore::HasDailyStore())
            values[5] = wallet.Balance(NetCore::UNDERMINE_REAL);
    }
    if (!force && values == m_netcoreBalances)
        return;

    WorldPacket data(SMSG_NETCORE_CURRENCIES, 49);
    data << uint8(0);
    data << NetCore::DARKMOON_TICKET_CURRENCY << tickets;
    if (NetCore::HasCurrencyStore())
        data << NetCore::HONOR_CURRENCY << values[1];
    if (m_netcoreVersion >= NetCore::VENDOR_VERSION)
    {
        data << NetCore::RANK_POINTS << values[2] << NetCore::PVP_RANK << values[3];
        if (NetCore::HasCurrencyStore())
            data << NetCore::MERCHANT_FAVOR << values[4];
        if (NetCore::HasDailyStore())
            data << NetCore::UNDERMINE_REAL << values[5];
    }
    data.put<uint8>(0, uint8((data.wpos() - 1) / 8));
    SendPacket(&data);
    m_netcoreBalances = values;
}

void WorldSession::HandleNetCoreTotemDestroyOpcode(WorldPackets::NetCore::TotemDestroy const& packet)
{
    Player* player = GetPlayer();
    if (!NetCoreVersion() || !player || packet.slot >= MAX_TOTEM_SLOT)
        return;
    if (Totem* totem = player->GetTotem(TotemSlot(packet.slot)))
        totem->UnSummon();
}
