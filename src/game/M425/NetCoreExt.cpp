#include "NetCoreExt.h"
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

    void InitializeCurrencyStore()
    {
        currencyStore = bool(CharacterDatabase.Query(
            "SELECT 1 FROM information_schema.tables WHERE table_schema = DATABASE() "
            "AND table_name = 'character_netcore_currency'"));
        sLog.Out(LOG_BASIC, LOG_LVL_MINIMAL, "NetCore currencies: Darkmoon tickets from bags, honor ledger %s",
            currencyStore ? "enabled" : "not installed (sql/custom/netcore_currency.sql)");
    }

    bool HasCurrencyStore()
    {
        return currencyStore;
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
    uint32 const honor = player->GetHonorMgr().GetHonorCurrency();
    if (!force && tickets == m_netcoreTickets && honor == m_netcoreHonor)
        return;

    WorldPacket data(SMSG_NETCORE_CURRENCIES, 17);
    data << uint8(NetCore::HasCurrencyStore() ? 2 : 1);
    data << NetCore::DARKMOON_TICKET_CURRENCY << tickets;
    if (NetCore::HasCurrencyStore())
        data << NetCore::HONOR_CURRENCY << honor;
    SendPacket(&data);
    m_netcoreTickets = tickets;
    m_netcoreHonor = honor;
}

void WorldSession::HandleNetCoreTotemDestroyOpcode(WorldPackets::NetCore::TotemDestroy const& packet)
{
    Player* player = GetPlayer();
    if (!NetCoreVersion() || !player || packet.slot >= MAX_TOTEM_SLOT)
        return;
    if (Totem* totem = player->GetTotem(TotemSlot(packet.slot)))
        totem->UnSummon();
}
