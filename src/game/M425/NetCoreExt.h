#ifndef MANGOS_NETCORE_EXT_H
#define MANGOS_NETCORE_EXT_H

#include "Common.h"
#include <map>
#include <set>
#include <memory>

class Player;
class Item;
class SpellCastTargets;
class Totem;
class Unit;
class QueryResult;
struct ItemPrototype;

// Server side of the NetCoreClient protocol extension (Server/Packets/NetCore.h):
//   SMSG_NETCORE_HELLO          u32 version the server speaks (reply to CMSG_LUA_USAGE "NCX1", u32 version)
//   SMSG_NETCORE_THREAT_UPDATE  packed unit guid, u32 count, count x (packed guid, u32 threat * 100), highest first
//   SMSG_NETCORE_THREAT_CLEAR   packed unit guid: the unit no longer has the player on its threat list
//   SMSG_NETCORE_TOTEM_UPDATE   u8 slot, u64 totem guid (0 when the slot emptied), u32 duration ms, u32 spell
//   CMSG_NETCORE_TOTEM_DESTROY  u8 slot (DestroyTotem)
//   SMSG_NETCORE_CURRENCIES     v2+: u8 count, count x (u32 CurrencyTypes ID, u32 balance), full snapshot
//   SMSG_LIST_INVENTORY         v3: optional trailer of u8 count, count x (u8 slot, u32 honor, u32 mark, u32 quantity)
//                               v4: u8 count, count x (u8 slot, u32 currency, u32 price, u32 mark, u32 quantity)
namespace NetCore
{
    // v5 hello appends the stock-crate catalogue, supplied only by an equipped realm.
    uint32 const EXTENSION_VERSION = 5;
    uint32 const CRATE_VERSION = 5;
    bool UseCrate(Player* player, Item* source, uint8 spellSlot, SpellCastTargets const& targets);
    uint32 const MULTI_CURRENCY_VERSION = 4;
    uint32 const VENDOR_VERSION = 3;
    uint32 const CURRENCY_VERSION = 2;
    uint32 const DARKMOON_TICKET_ITEM = 19182;
    uint32 const DARKMOON_TICKET_CURRENCY = 515;
    uint32 const HONOR_CURRENCY = 1792;
    uint32 const HONOR_CAP = 25000; // CurrencyTypes, build 1.60.1.71139
    uint32 const MERCHANT_FAVOR = 3402;
    uint32 const RANK_POINTS = 3468;
    uint32 const UNDERMINE_REAL = 3469;
    uint32 const PVP_RANK = 3473;
    uint32 const REAL_CAP = 165;

    struct VendorCost
    {
        uint32 price = 0;
        uint32 mark = 0;
        uint32 amount = 0;
        uint32 currency = HONOR_CURRENCY;
    };
    VendorCost GetVendorCost(uint32 version, uint32 vendor, ItemPrototype const& item, uint32 flags = 0);
    uint32 CrateReward(uint32 quest, uint32 item, uint32 count);
    bool HasDailyStore();

    class Wallet
    {
    public:
        void Load(std::unique_ptr<QueryResult> balances, std::unique_ptr<QueryResult> claims);
        void Save(uint32 guid);
        uint32 Balance(uint32 id) const;
        void AddHonor(float cp);
        void RewardQuest(uint32 quest, uint32 item, uint32 count);
        void LootBoss(uint32 entry, uint32 day);
        void Spend(uint32 currency, uint32 amount);

    private:
        void Credit(uint32 id, uint32 amount, uint32 cap);
        std::map<uint32, uint32> balances;
        std::set<uint32> changed;
        std::map<uint32, uint32> claimed;
        std::set<uint32> newClaims;
    };

    void InitializeCurrencyStore();
    bool HasCurrencyStore();
    uint32 const THREAT_UPDATE_INTERVAL = 500;
    uint32 const MAX_THREAT_ENTRIES = 40;

    void UpdateThreat(Player* player, uint32 diff);
    void SendTotem(Unit* owner, uint8 slot, Totem const* totem);
}

#endif
