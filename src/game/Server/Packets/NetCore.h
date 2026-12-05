#ifndef MANGOS_PACKETS_NETCORE_H
#define MANGOS_PACKETS_NETCORE_H

#include "Packet.h"

// NetCoreClient protocol extension: opcodes past the 1.12.1 table that the stock client never sends.
// The client announces itself with CMSG_LUA_USAGE carrying HELLO_MAGIC; the stock server skips that unhandled
// opcode, ours answers SMSG_NETCORE_HELLO and only then sends SMSG_NETCORE_* (or accepts CMSG_NETCORE_*).
#if SUPPORTED_CLIENT_BUILD > CLIENT_BUILD_1_11_2
namespace WorldPackets { namespace NetCore
{
    class Hello final : public ClientPacket
    {
    public:
        static uint32 const HELLO_MAGIC = 0x3158434E; // "NCX1"
        uint32 magic = 0;
        uint32 version = 0;

        explicit Hello() : ClientPacket(CMSG_LUA_USAGE) {}
        void ReadFromWorldPacket(WorldPacket& recv_data) override
        {
            if (recv_data.size() >= 8)
                recv_data >> magic >> version;
        }
    };

    class TotemDestroy final : public ClientPacket
    {
    public:
        uint8 slot = 0;

        explicit TotemDestroy() : ClientPacket(CMSG_NETCORE_TOTEM_DESTROY) {}
        void ReadFromWorldPacket(WorldPacket& recv_data) override { recv_data >> slot; }
    };
}}
#endif

#endif
