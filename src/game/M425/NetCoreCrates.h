#ifndef MANGOS_NETCORE_CRATES_H
#define MANGOS_NETCORE_CRATES_H

#include "Common.h"
class WorldPacket;

namespace NetCore
{
    uint32 const FORGED_RECEIPT = 262902;
    void InitializeCrates();
    bool HasCrates();
    void WriteCrates(WorldPacket& reply);
}
#endif
