#ifndef MANGOS_NETCORE_EXT_H
#define MANGOS_NETCORE_EXT_H

#include "Common.h"

class Player;
class Totem;
class Unit;

// Server side of the NetCoreClient protocol extension (Server/Packets/NetCore.h):
//   SMSG_NETCORE_HELLO          u32 version the server speaks (reply to CMSG_LUA_USAGE "NCX1", u32 version)
//   SMSG_NETCORE_THREAT_UPDATE  packed unit guid, u32 count, count x (packed guid, u32 threat * 100), highest first
//   SMSG_NETCORE_THREAT_CLEAR   packed unit guid: the unit no longer has the player on its threat list
//   SMSG_NETCORE_TOTEM_UPDATE   u8 slot, u64 totem guid (0 when the slot emptied), u32 duration ms, u32 spell
//   CMSG_NETCORE_TOTEM_DESTROY  u8 slot (DestroyTotem)
//   SMSG_NETCORE_CURRENCIES     v2 only: u8 count, count x (u32 CurrencyTypes ID, u32 balance), full snapshot
namespace NetCore
{
    uint32 const EXTENSION_VERSION = 2;
    uint32 const CURRENCY_VERSION = 2;
    uint32 const DARKMOON_TICKET_ITEM = 19182;
    uint32 const DARKMOON_TICKET_CURRENCY = 515;
    uint32 const HONOR_CURRENCY = 1792;
    uint32 const HONOR_CAP = 25000; // CurrencyTypes, build 1.60.1.71139

    void InitializeCurrencyStore();
    bool HasCurrencyStore();
    uint32 const THREAT_UPDATE_INTERVAL = 500;
    uint32 const MAX_THREAT_ENTRIES = 40;

    void UpdateThreat(Player* player, uint32 diff);
    void SendTotem(Unit* owner, uint8 slot, Totem const* totem);
}

#endif
