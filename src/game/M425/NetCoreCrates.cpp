#include "NetCoreCrates.h"
#include "NetCoreExt.h"
#include "Mail.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "Utilities/Random.h"
#include "SpellCastTargetsInfo.h"
#include "SpellDefines.h"
#include "WorldPacket.h"
#include "WorldSession.h"

namespace NetCore
{
    static uint32 const UNLABELED = 248549;
    static uint32 const NOTARIZED = 262917;
    struct Crate
    {
        uint32 result = 0;
        std::map<uint32, uint8> bundles;
    };
    static std::map<uint32, Crate> crates;

    void InitializeCrates()
    {
        crates.clear();
        if (!HasCurrencyStore() || !WorldDatabase.Query("SELECT 1 FROM information_schema.tables WHERE "
                "table_schema=DATABASE() AND table_name='netcore_crate_bundle'"))
            return;
        auto rows = WorldDatabase.Query("SELECT label,material,amount,sealed FROM netcore_crate_bundle");
        std::map<uint32, Crate> catalog;
        uint32 count = 0;
        if (rows && rows->GetRowCount() == 96)
        {
            do
            {
                Field* row = rows->Fetch();
                uint32 const label = row[0].GetUInt32(), material = row[1].GetUInt32();
                uint32 const amount = row[2].GetUInt32(), result = row[3].GetUInt32();
                // Stock Crate has four gathering and four crafting grades. No elite recipe.
                if (!((label >= 248682 && label <= 248699 && result >= 248765 && result <= 248768) ||
                      (label >= 248702 && label <= 248713 && result >= 248770 && result <= 248773)) ||
                    !amount || amount > 255 || material >= 248549 || !sObjectMgr.GetItemPrototype(material) ||
                    !sObjectMgr.GetItemPrototype(label) || !sObjectMgr.GetItemPrototype(result))
                    break;
                Crate& crate = catalog[label];
                if ((crate.result && crate.result != result) || !crate.bundles.emplace(material, uint8(amount)).second)
                    break;
                crate.result = result;
                ++count;
            } while (rows->NextRow());
        }
        if (catalog.size() != 30 || count != 96 || !sObjectMgr.GetItemPrototype(UNLABELED) ||
            !sObjectMgr.GetItemPrototype(FORGED_RECEIPT) || !sObjectMgr.GetItemPrototype(NOTARIZED))
        {
            sLog.Out(LOG_BASIC, LOG_LVL_ERROR, "NetCore crates: incomplete bundle or item data, disabled");
            return;
        }
        crates.swap(catalog);
        sLog.Out(LOG_BASIC, LOG_LVL_MINIMAL, "NetCore crates: %u labels, %u bundles", uint32(crates.size()), count);
    }

    bool HasCrates() { return !crates.empty(); }

    void WriteCrates(WorldPacket& reply)
    {
        reply << uint8(crates.size());
        for (auto const& pair : crates)
        {
            Crate const& crate = pair.second;
            reply << pair.first << crate.result << uint8(crate.bundles.size());
            for (auto const& bundle : crate.bundles)
                reply << bundle.first << bundle.second;
        }
    }

    // 1.12 has no Stock Crate spells. Interpret only these specific use-item requests.
    // false delegates to the normal handler, true means handled (including errors).
    bool UseCrate(Player* player, Item* source, uint8 spellSlot, SpellCastTargets const& targets)
    {
        if (player->GetSession()->NetCoreVersion() < CRATE_VERSION || !HasCrates())
            return false;
        uint32 const entry = source->GetEntry();
        auto const crate = crates.find(entry);
        if (entry != UNLABELED && entry != FORGED_RECEIPT && crate == crates.end())
            return false;
        auto reject = [&](InventoryResult error)
        {
            player->SendEquipError(error, source, nullptr);
            return true;
        };
        if (spellSlot || player->IsSavingDisabled() || !Player::IsInventoryPos(source->GetPos()) || !player->IsSelfMover() ||
            !player->IsAlive() || player->IsInCombat() || player->GetTradeData() || source->IsInTrade() ||
            player->IsNonMeleeSpellCasted(false))
            return reject(EQUIP_ERR_CANT_DO_RIGHT_NOW);

        Item* target = nullptr;
        uint32 result, quantity = 0;
        if (entry == UNLABELED)
        {
            if (targets.m_targetMask)
                return reject(EQUIP_ERR_ITEM_NOT_FOUND);
            result = std::next(crates.begin(), urand(0, uint32(crates.size()) - 1))->first;
        }
        else
        {
            if (targets.m_targetMask != TARGET_FLAG_ITEM)
                return reject(EQUIP_ERR_ITEM_NOT_FOUND);
            target = player->GetItemByGuid(targets.getItemTargetGuid());
            if (!target || target == source || !Player::IsInventoryPos(target->GetPos()) || target->IsInTrade())
                return reject(EQUIP_ERR_ITEM_NOT_FOUND);
            if (entry == FORGED_RECEIPT)
            {
                if (!crates.count(target->GetEntry()))
                    return reject(EQUIP_ERR_MISSING_REAGENT);
                result = NOTARIZED;
            }
            else
            {
                auto const bundle = crate->second.bundles.find(target->GetEntry());
                if (bundle == crate->second.bundles.end() || !player->HasItemCount(bundle->first, bundle->second))
                    return reject(EQUIP_ERR_MISSING_REAGENT);
                quantity = bundle->second;
                result = crate->second.result;
            }
        }

        // Allocate before touching either input. Like Forever's StoreClassicSpellLoot,
        // try the bags *after* consumption, then mail any overflow to the same owner.
        Item* output = Item::CreateItem(result, 1, player->GetObjectGuid());
        if (!output)
            return reject(EQUIP_ERR_CANT_DO_RIGHT_NOW);
        uint32 one = 1;
        if (quantity)
            player->DestroyItemCount(target->GetEntry(), quantity, true);
        else if (target)
            player->DestroyItemCount(target, one, true);
        one = 1;
        player->DestroyItemCount(source, one, true);
        ItemPosCountVec dest;
        if (player->CanStoreNewItem(NULL_BAG, NULL_SLOT, dest, result, 1) == EQUIP_ERR_OK)
        {
            player->ItemAddedQuestCheck(result, 1);
            output = player->StoreItem(dest, output, true);
            player->SaveInventoryAndGoldToDB();
            player->SendNewItem(output, 1, true, true, false);
        }
        else
        {
            CharacterDatabase.BeginTransaction(player->GetGUIDLow());
            player->SaveInventoryAndGoldToDB();
            output->SetBinding(true);
            output->SaveToDB();
            MailDraft(output->GetProto()->Name1).AddItem(output).SendMailTo(player,
                MailSender(MAIL_CREATURE, player->GetTeam() == HORDE ? 256386u : 256390u), MAIL_CHECK_MASK_COPIED);
            CharacterDatabase.CommitTransaction();
        }
        return true;
    }
}
