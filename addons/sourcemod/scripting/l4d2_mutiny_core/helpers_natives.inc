// Left4Mutiny Core Submodule: Helpers, Survivor Snapshots & Native Implementations

// ============================================================================
// Helpers & Snapshots
// ============================================================================
int GetEffectiveHumanCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        int team = GetClientTeam(i);
        if (team == MUTINY_TEAM_SURVIVOR || g_bIsMutinied[i])
        {
            count++;
        }
    }
    return count;
}

bool IsClientTankMutiny(int client)
{
    return (g_bIsMutinied[client] && (g_eReason[client] == MutinyReason_TankTakeOver || g_iTargetClass[client] == MUTINY_ZC_TANK));
}

int GetActiveTankMutinyCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (Mutiny_IsValidHuman(i) && IsClientTankMutiny(i) && !g_bReturning[i])
        {
            count++;
        }
    }
    return count;
}

int GetActiveMutinyCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (Mutiny_IsValidHuman(i) && g_bIsMutinied[i])
        {
            count++;
        }
    }
    return count;
}

int GetOccupiedSlotCount()
{
    int count = 0;
    bool bypassTank = g_cvTankBypassSlotLimit.BoolValue;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i])
        {
            continue;
        }
        if (bypassTank && IsClientTankMutiny(i))
        {
            continue;
        }
        count++;
    }
    return count;
}

int GetMaxActiveSlots()
{
    int humans = GetEffectiveHumanCount();
    int divisor = g_cvPlayerDivisor.IntValue;
    if (divisor < 1) divisor = 1;

    int slots = humans / divisor;
    if (slots < 1 && g_cvAllowLowPopTest.BoolValue && humans >= 1)
    {
        slots = 1;
    }
    return slots;
}

bool HasTeamLeftStartArea()
{
    if (g_bTeamLeftSafeAreaFallback || L4D_HasAnySurvivorLeftSafeArea())
    {
        g_bTeamLeftSafeAreaFallback = true;
        return true;
    }

    // Custom-map fallback: maps without standard start-saferoom nav tags still unlock once any survivor moves out
    if (g_bHasRoundStartOrigin)
    {
        float pos[3];
        for (int i = 1; i <= MaxClients; i++)
        {
            if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
            {
                continue;
            }
            GetClientAbsOrigin(i, pos);
            if (GetVectorDistance(pos, g_vRoundStartOrigin) >= 650.0)
            {
                g_bTeamLeftSafeAreaFallback = true;
                return true;
            }
        }
    }
    return false;
}

bool IsInSafeRoomBlockZone()
{
    if (g_bSafeRoomRecalled)
    {
        return true;
    }
    if (!L4D_HasMapStarted())
    {
        return false;
    }
    // On Finale maps, survivors hold out near 90%+ flow; allow mutiny & finale Tanks until finale_vehicle_leaving
    if (L4D_IsMissionFinalMap())
    {
        return false;
    }
    float maxFlow = L4D2Direct_GetMapMaxFlowDistance();
    bool flowReliable = (maxFlow >= 1500.0);
    float blockPct = g_cvSafeRoomBlockPct.FloatValue;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        bool inFirst = L4D_IsInFirstCheckpoint(i);
        if (L4D_IsInLastCheckpoint(i) && !inFirst)
        {
            return true;
        }
        if (flowReliable && !inFirst && blockPct < 1.0)
        {
            float flow = L4D2Direct_GetFlowDistance(i);
            if (flow > 0.0 && flow <= (maxFlow * 1.15) && (flow / maxFlow) >= blockPct)
            {
                return true;
            }
        }
    }
    return false;
}

bool AreAllAliveSurvivorsInLastCheckpoint()
{
    if (!L4D_HasMapStarted() || L4D_IsMissionFinalMap())
    {
        return false;
    }
    int aliveCount = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        aliveCount++;
        if (!L4D_IsInLastCheckpoint(i) || L4D_IsInFirstCheckpoint(i))
        {
            return false;
        }
    }
    return (aliveCount > 0);
}

bool IsBotOwnedByAnyone(int botUserId)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_bIsMutinied[i] && g_iOwnedBotUserId[i] == botUserId)
        {
            return true;
        }
    }
    return false;
}

bool IsPlayerPinnedOrHanging(int client)
{
    if (GetEntProp(client, Prop_Send, "m_isHangingFromLedge") == 1) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_tongueOwner") > 0) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_pounceAttacker") > 0) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_jockeyAttacker") > 0) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_carryAttacker") > 0) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_pummelAttacker") > 0) return true;
    return false;
}

bool IsValidWeaponClass(int ent, const char[] expectedClass)
{
    if (ent <= MaxClients || !IsValidEntity(ent))
    {
        return false;
    }
    char cls[64];
    GetEntityClassname(ent, cls, sizeof(cls));
    return StrEqual(cls, expectedClass);
}

void EquipWeaponEntity(int client, int wep)
{
    if (wep > MaxClients && IsValidEntity(wep))
    {
        char cls[64];
        GetEntityClassname(wep, cls, sizeof(cls));
        FakeClientCommand(client, "use %s", cls);
    }
}

int FindNeedyTeammateForMedkit(int bot, float maxRange)
{
    float botPos[3], matePos[3];
    GetClientAbsOrigin(bot, botPos);

    int best = 0;
    float bestScore = 9999.0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == bot || !IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        if (L4D_IsPlayerIncapacitated(i) || IsPlayerPinnedOrHanging(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, matePos);
        float dist = GetVectorDistance(botPos, matePos);
        if (dist > maxRange)
        {
            continue;
        }

        int realHp = GetClientHealth(i);
        int tempHp = L4D_GetPlayerTempHealth(i);
        bool isBW  = (GetEntProp(i, Prop_Send, "m_bIsOnThirdStrike") == 1);

        bool qualifies = (isBW || (realHp <= g_cvBotMedkitRealHp.IntValue && tempHp >= 10) || (realHp + tempHp) <= g_cvBotMedkitRealHp.IntValue);
        if (qualifies)
        {
            float score = float(realHp + tempHp) - (isBW ? 100.0 : 0.0);
            if (score < bestScore)
            {
                bestScore = score;
                best = i;
            }
        }
    }
    return best;
}

int FindNearbyPinningThreat(int bot, float maxRange)
{
    float botPos[3], matePos[3];
    GetClientAbsOrigin(bot, botPos);

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == bot || !IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, matePos);
        if (GetVectorDistance(botPos, matePos) > maxRange)
        {
            continue;
        }
        int attacker = GetEntPropEnt(i, Prop_Send, "m_pounceAttacker");
        if (attacker <= 0) attacker = GetEntPropEnt(i, Prop_Send, "m_jockeyAttacker");
        if (attacker <= 0) attacker = GetEntPropEnt(i, Prop_Send, "m_pummelAttacker");
        if (attacker <= 0) attacker = GetEntPropEnt(i, Prop_Send, "m_tongueOwner");
        if (Mutiny_IsValidClient(attacker) && IsPlayerAlive(attacker))
        {
            return attacker;
        }
    }
    return 0;
}

void ComputeAimAngles(int bot, int target, float ang[3])
{
    float botEye[3], targetEye[3], vec[3];
    GetClientEyePosition(bot, botEye);
    GetClientEyePosition(target, targetEye);
    MakeVectorFromPoints(botEye, targetEye, vec);
    GetVectorAngles(vec, ang);
}

void AimBotAtTarget(int bot, int target)
{
    float ang[3];
    ComputeAimAngles(bot, target, ang);
    TeleportEntity(bot, NULL_VECTOR, ang, NULL_VECTOR);
}

bool FindValidatedSafePos(int victim, float pos[3])
{
    float mins[3] = {-16.0, -16.0, 0.0};
    float maxs[3] = { 16.0,  16.0, 72.0};
    float tryPos[3];
    tryPos = pos;
    tryPos[2] += 10.0;

    Handle tr = TR_TraceHullFilterEx(tryPos, tryPos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnorePlayers, victim);
    bool hit = TR_DidHit(tr);
    delete tr;
    if (!hit)
    {
        pos = tryPos;
        return true;
    }

    // Fallback: locate nearest alive teammate's position
    float bestDist = 999999.0;
    float matePos[3];
    bool found = false;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == victim || !IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i) || L4D_IsPlayerIncapacitated(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, matePos);
        float d = GetVectorDistance(pos, matePos);
        if (d < bestDist)
        {
            bestDist = d;
            pos = matePos;
            pos[2] += 10.0;
            found = true;
        }
    }
    return found;
}

public bool TraceFilter_IgnorePlayers(int entity, int contentsMask, any data)
{
    return (entity <= 0 || entity > MaxClients);
}

void ReadWeaponSlotName(int target, int slot, char[] outName, int maxlen, bool &isDualPistol)
{
    outName[0] = '\0';
    int wep = GetPlayerWeaponSlot(target, slot);
    if (wep <= MaxClients || !IsValidEntity(wep))
    {
        return;
    }

    char cls[64];
    GetEntityClassname(wep, cls, sizeof(cls));
    if (slot == 1)
    {
        if (StrEqual(cls, "weapon_melee", false))
        {
            if (HasEntProp(wep, Prop_Data, "m_strMapSetScriptName"))
            {
                char meleeScript[64];
                GetEntPropString(wep, Prop_Data, "m_strMapSetScriptName", meleeScript, sizeof(meleeScript));
                if (meleeScript[0] != '\0')
                {
                    strcopy(outName, maxlen, meleeScript);
                    return;
                }
            }
            // Fallback if melee script name is empty on custom maps so secondary is never lost
            strcopy(outName, maxlen, "weapon_pistol");
            return;
        }
        if (StrEqual(cls, "weapon_pistol", false) && HasEntProp(wep, Prop_Send, "m_isDualWielding"))
        {
            isDualPistol = (GetEntProp(wep, Prop_Send, "m_isDualWielding") == 1);
        }
    }
    strcopy(outName, maxlen, cls);
}

void TakeSurvivorSnapshot(int client)
{
    g_bHasSnapshot[client]         = true;
    g_iSnapHealth[client]          = GetClientHealth(client);
    g_fSnapTempHealth[client]      = L4D_GetTempHealth(client);
    g_iSnapRevives[client]         = GetEntProp(client, Prop_Send, "m_currentReviveCount");
    g_iSnapThirdStrike[client]     = GetEntProp(client, Prop_Send, "m_bIsOnThirdStrike");
    g_iSnapCharacter[client]       = GetEntProp(client, Prop_Send, "m_survivorCharacter");
    g_bSnapDualPistol[client]      = false;
    g_iSnapPrimaryClip[client]         = -1;
    g_iSnapPrimaryAmmo[client]         = -1;
    g_iSnapPrimaryUpgrades[client]     = 0;
    g_iSnapPrimaryUpgradedAmmo[client] = 0;
    GetClientModel(client, g_sSnapModel[client], sizeof(g_sSnapModel[]));
    GetClientAbsOrigin(client, g_vSnapOrigin[client]);

    for (int slot = 0; slot < 5; slot++)
    {
        bool isDual = false;
        ReadWeaponSlotName(client, slot, g_sSnapWeapons[client][slot], sizeof(g_sSnapWeapons[][]), isDual);
        if (slot == 1)
        {
            g_bSnapDualPistol[client] = isDual;
        }

        if (slot == 0)
        {
            int wep = GetPlayerWeaponSlot(client, 0);
            if (wep > MaxClients && IsValidEntity(wep))
            {
                if (HasEntProp(wep, Prop_Send, "m_iClip1"))
                {
                    g_iSnapPrimaryClip[client] = GetEntProp(wep, Prop_Send, "m_iClip1");
                }
                if (HasEntProp(wep, Prop_Send, "m_iPrimaryAmmoType"))
                {
                    int ammoType = GetEntProp(wep, Prop_Send, "m_iPrimaryAmmoType");
                    if (ammoType >= 0 && ammoType < 32)
                    {
                        g_iSnapPrimaryAmmo[client] = GetEntProp(client, Prop_Send, "m_iAmmo", _, ammoType);
                    }
                }
                if (HasEntProp(wep, Prop_Send, "m_upgradeBitVec"))
                {
                    g_iSnapPrimaryUpgrades[client] = GetEntProp(wep, Prop_Send, "m_upgradeBitVec");
                }
                if (HasEntProp(wep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded"))
                {
                    g_iSnapPrimaryUpgradedAmmo[client] = GetEntProp(wep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded");
                }
            }
        }
    }
}

void MergeBotWeaponsIntoSnapshot(int client, int bot)
{
    if (!Mutiny_IsValidClient(bot) || !IsPlayerAlive(bot))
    {
        return;
    }

    char botWep[64];
    bool botDual = false;

    // Prefer bot's current primary if present, otherwise keep player's pre-mutiny primary!
    ReadWeaponSlotName(bot, 0, botWep, sizeof(botWep), botDual);
    if (botWep[0] != '\0')
    {
        strcopy(g_sSnapWeapons[client][0], sizeof(g_sSnapWeapons[][]), botWep);
        int wep = GetPlayerWeaponSlot(bot, 0);
        if (wep > MaxClients && IsValidEntity(wep))
        {
            if (HasEntProp(wep, Prop_Send, "m_iClip1"))
            {
                g_iSnapPrimaryClip[client] = GetEntProp(wep, Prop_Send, "m_iClip1");
            }
            if (HasEntProp(wep, Prop_Send, "m_iPrimaryAmmoType"))
            {
                int ammoType = GetEntProp(wep, Prop_Send, "m_iPrimaryAmmoType");
                if (ammoType >= 0 && ammoType < 32)
                {
                    g_iSnapPrimaryAmmo[client] = GetEntProp(bot, Prop_Send, "m_iAmmo", _, ammoType);
                }
            }
            if (HasEntProp(wep, Prop_Send, "m_upgradeBitVec"))
            {
                g_iSnapPrimaryUpgrades[client] = GetEntProp(wep, Prop_Send, "m_upgradeBitVec");
            }
            if (HasEntProp(wep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded"))
            {
                g_iSnapPrimaryUpgradedAmmo[client] = GetEntProp(wep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded");
            }
        }
    }

    // Prefer bot's current secondary if present, otherwise keep original secondary
    botDual = false;
    ReadWeaponSlotName(bot, 1, botWep, sizeof(botWep), botDual);
    if (botWep[0] != '\0')
    {
        strcopy(g_sSnapWeapons[client][1], sizeof(g_sSnapWeapons[][]), botWep);
        g_bSnapDualPistol[client] = botDual;
    }

    // Update consumable slots (2..4) from bot if bot is carrying them
    for (int slot = 2; slot < 5; slot++)
    {
        bool dummy = false;
        ReadWeaponSlotName(bot, slot, botWep, sizeof(botWep), dummy);
        if (botWep[0] != '\0')
        {
            strcopy(g_sSnapWeapons[client][slot], sizeof(g_sSnapWeapons[][]), botWep);
        }
    }
    g_bHasSnapshot[client] = true;
}

void CopySnapshotToPostWeaponBackup(int client)
{
    if (!g_bHasSnapshot[client])
    {
        return;
    }
    g_bHasPostWeaponBackup[client] = true;
    g_bPostDualPistol[client]      = g_bSnapDualPistol[client];
    g_iPostPrimaryClip[client]         = g_iSnapPrimaryClip[client];
    g_iPostPrimaryAmmo[client]         = g_iSnapPrimaryAmmo[client];
    g_iPostPrimaryUpgrades[client]     = g_iSnapPrimaryUpgrades[client];
    g_iPostPrimaryUpgradedAmmo[client] = g_iSnapPrimaryUpgradedAmmo[client];
    for (int slot = 0; slot < 5; slot++)
    {
        strcopy(g_sPostWeapons[client][slot], sizeof(g_sPostWeapons[][]), g_sSnapWeapons[client][slot]);
    }
}

int GiveWeaponSlotSafely(int client, int slot, const char[] weaponName, bool isDualPistol, int clip, int ammo, int upgrades, int upgradedAmmo = 0)
{
    if (weaponName[0] == '\0')
    {
        return -1;
    }

    int newWep = GivePlayerItem(client, weaponName);
    if (newWep <= MaxClients || !IsValidEntity(newWep))
    {
        // Fallback for secondary melee scripts that fail to spawn on a map
        if (slot == 1 && !StrEqual(weaponName, "weapon_pistol", false))
        {
            newWep = GivePlayerItem(client, "weapon_pistol");
        }
        return newWep;
    }

    if (slot == 1 && isDualPistol && StrEqual(weaponName, "weapon_pistol", false))
    {
        GivePlayerItem(client, "weapon_pistol");
    }

    if (slot == 0)
    {
        if (clip >= 0 && HasEntProp(newWep, Prop_Send, "m_iClip1"))
        {
            SetEntProp(newWep, Prop_Send, "m_iClip1", clip);
        }
        if (ammo >= 0 && HasEntProp(newWep, Prop_Send, "m_iPrimaryAmmoType"))
        {
            int ammoType = GetEntProp(newWep, Prop_Send, "m_iPrimaryAmmoType");
            if (ammoType >= 0 && ammoType < 32)
            {
                SetEntProp(client, Prop_Send, "m_iAmmo", ammo, _, ammoType);
            }
        }
        if (upgrades != 0 && HasEntProp(newWep, Prop_Send, "m_upgradeBitVec"))
        {
            SetEntProp(newWep, Prop_Send, "m_upgradeBitVec", upgrades);
        }
        if (upgradedAmmo > 0 && HasEntProp(newWep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded"))
        {
            SetEntProp(newWep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded", upgradedAmmo);
        }
    }
    return newWep;
}

void SyncOwnedBotWeaponsFromSnapshot(int owner, int bot)
{
    if (!Mutiny_IsValidHuman(owner) || !g_bHasSnapshot[owner]
        || !Mutiny_IsValidClient(bot) || !IsFakeClient(bot)
        || GetClientTeam(bot) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(bot))
    {
        return;
    }

    // Slot 0 (Primary): if bot spawned without the player's primary weapon, restore it onto the bot
    if (g_sSnapWeapons[owner][0][0] != '\0')
    {
        int curPri = GetPlayerWeaponSlot(bot, 0);
        bool needPri = (curPri <= MaxClients || !IsValidEntity(curPri));
        if (!needPri)
        {
            char curPriName[64];
            bool dummyDual = false;
            ReadWeaponSlotName(bot, 0, curPriName, sizeof(curPriName), dummyDual);
            if (!StrEqual(curPriName, g_sSnapWeapons[owner][0], false))
            {
                RemovePlayerItem(bot, curPri);
                RemoveEntity(curPri);
                needPri = true;
            }
        }
        if (needPri)
        {
            GiveWeaponSlotSafely(bot, 0, g_sSnapWeapons[owner][0], false,
                g_iSnapPrimaryClip[owner], g_iSnapPrimaryAmmo[owner],
                g_iSnapPrimaryUpgrades[owner], g_iSnapPrimaryUpgradedAmmo[owner]);
        }
    }

    // Slot 1 (Secondary): restore if bot lost player's melee / magnum / dual pistol
    if (g_sSnapWeapons[owner][1][0] != '\0')
    {
        int curSec = GetPlayerWeaponSlot(bot, 1);
        char curSecName[64];
        bool curDual = false;
        if (curSec > MaxClients && IsValidEntity(curSec))
        {
            ReadWeaponSlotName(bot, 1, curSecName, sizeof(curSecName), curDual);
        }
        if (curSec <= MaxClients || !StrEqual(curSecName, g_sSnapWeapons[owner][1], false) || (g_bSnapDualPistol[owner] && !curDual))
        {
            if (curSec > MaxClients && IsValidEntity(curSec))
            {
                RemovePlayerItem(bot, curSec);
                RemoveEntity(curSec);
            }
            GiveWeaponSlotSafely(bot, 1, g_sSnapWeapons[owner][1], g_bSnapDualPistol[owner], -1, -1, 0);
            if (GetPlayerWeaponSlot(bot, 1) <= MaxClients)
            {
                GivePlayerItem(bot, "weapon_pistol");
            }
        }
    }

    // Slots 2..4 (Throwable / Medkit / Pills): restore any missing items
    for (int slot = 2; slot < 5; slot++)
    {
        if (g_sSnapWeapons[owner][slot][0] != '\0' && GetPlayerWeaponSlot(bot, slot) <= MaxClients)
        {
            GiveWeaponSlotSafely(bot, slot, g_sSnapWeapons[owner][slot], false, -1, -1, 0);
        }
    }
}

void EnsureReturnedSurvivorWeapons(int client, bool restoreAllMissingSlots)
{
    if (!Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(client))
    {
        return;
    }
    if (!g_bHasPostWeaponBackup[client])
    {
        // Still guarantee survivor at least has a pistol if secondary slot is completely empty
        if (GetPlayerWeaponSlot(client, 1) <= MaxClients)
        {
            GivePlayerItem(client, "weapon_pistol");
        }
        return;
    }

    // 1. Primary weapon (slot 0): if missing after return, restore saved primary weapon!
    if (GetPlayerWeaponSlot(client, 0) <= MaxClients && g_sPostWeapons[client][0][0] != '\0')
    {
        GiveWeaponSlotSafely(client, 0, g_sPostWeapons[client][0], false,
            g_iPostPrimaryClip[client], g_iPostPrimaryAmmo[client], g_iPostPrimaryUpgrades[client], g_iPostPrimaryUpgradedAmmo[client]);
        LogMessage("[Left4Mutiny] Restored missing primary weapon (%s) for %N after return", g_sPostWeapons[client][0], client);
    }

    // 2. Secondary weapon (slot 1): NEVER allow survivor to be left with empty secondary!
    int curSec = GetPlayerWeaponSlot(client, 1);
    if (curSec <= MaxClients)
    {
        if (g_sPostWeapons[client][1][0] != '\0')
        {
            GiveWeaponSlotSafely(client, 1, g_sPostWeapons[client][1], g_bPostDualPistol[client], -1, -1, 0);
        }
        if (GetPlayerWeaponSlot(client, 1) <= MaxClients)
        {
            GivePlayerItem(client, "weapon_pistol");
        }
    }
    else if (restoreAllMissingSlots && g_sPostWeapons[client][1][0] != '\0')
    {
        // If fresh-spawn gave a plain single pistol when player had a melee/magnum/dual pistols, restore it safely
        char curSecName[64];
        bool curDual = false;
        ReadWeaponSlotName(client, 1, curSecName, sizeof(curSecName), curDual);
        if (!StrEqual(curSecName, g_sPostWeapons[client][1], false) || (g_bPostDualPistol[client] && !curDual))
        {
            RemovePlayerItem(client, curSec);
            RemoveEntity(curSec);
            GiveWeaponSlotSafely(client, 1, g_sPostWeapons[client][1], g_bPostDualPistol[client], -1, -1, 0);
            if (GetPlayerWeaponSlot(client, 1) <= MaxClients)
            {
                GivePlayerItem(client, "weapon_pistol");
            }
        }
    }

    // 3. Consumables (slots 2..4): restore any missing items if player went through fresh-spawn fallback/drift
    if (restoreAllMissingSlots)
    {
        for (int slot = 2; slot < 5; slot++)
        {
            if (GetPlayerWeaponSlot(client, slot) <= MaxClients && g_sPostWeapons[client][slot][0] != '\0')
            {
                GiveWeaponSlotSafely(client, slot, g_sPostWeapons[client][slot], false, -1, -1, 0);
            }
        }
    }
}

void ApplySurvivorSnapshot(int client)
{
    if (!g_bHasSnapshot[client])
    {
        return;
    }

    int targetHp = (g_iSnapHealth[client] > 0) ? g_iSnapHealth[client] : 50;
    SetEntityHealth(client, targetHp);
    L4D_SetTempHealth(client, (g_fSnapTempHealth[client] > 0.0) ? g_fSnapTempHealth[client] : 0.0);
    SetEntProp(client, Prop_Send, "m_currentReviveCount", g_iSnapRevives[client]);
    SetEntProp(client, Prop_Send, "m_bIsOnThirdStrike", g_iSnapThirdStrike[client]);

    // Replace default loadout slots 0..4 safely (never leaving secondary empty!)
    for (int slot = 0; slot < 5; slot++)
    {
        int cur = GetPlayerWeaponSlot(client, slot);
        if (cur > MaxClients && IsValidEntity(cur))
        {
            RemovePlayerItem(client, cur);
            RemoveEntity(cur);
        }
        if (g_sSnapWeapons[client][slot][0] == '\0')
        {
            if (slot == 1)
            {
                GivePlayerItem(client, "weapon_pistol");
            }
            continue;
        }
        GiveWeaponSlotSafely(client, slot, g_sSnapWeapons[client][slot],
            (slot == 1) ? g_bSnapDualPistol[client] : false,
            g_iSnapPrimaryClip[client], g_iSnapPrimaryAmmo[client], g_iSnapPrimaryUpgrades[client], g_iSnapPrimaryUpgradedAmmo[client]);
        if (slot == 1 && GetPlayerWeaponSlot(client, 1) <= MaxClients)
        {
            GivePlayerItem(client, "weapon_pistol");
        }
    }
}

void ClearClientTimers(int client)
{
    delete g_hDurationTimer[client];
    delete g_hGhostTimer[client];
    delete g_hRespawnTimer[client];
}

void ResetClientState(int client)
{
    ClearClientTimers(client);
    g_bIsMutinied[client]           = false;
    g_bReturning[client]            = false;
    g_bExpectingBotReplace[client]  = false;
    g_bWasDeadUnrescued[client]     = false;
    g_bHpScaledThisLife[client]     = false;
    g_bAllowPluginMaterialize[client] = false;
    g_bSpoofedVersusMode[client]    = false;
    g_bSuppressNextSIDeath[client]  = false;
    g_iRespawnCountdown[client]     = 0;
    g_fNextGhostWarp[client]        = 0.0;
    g_fNextGhostClassSwitch[client] = 0.0;
    g_fNextGhostAttack[client]      = 0.0;
    g_fGhostEnterTime[client]       = 0.0;
    g_fFarFromSurvSince[client]     = 0.0;
    g_fNextFarWarpTime[client]      = 0.0;
    g_fNextFarWarpHint[client]      = 0.0;
    g_fStrandedTeam3Since[client]   = 0.0;
    g_fNextStrandedRecover[client]  = 0.0;
    g_iLastButtons[client]          = 0;
    g_eReason[client]               = MutinyReason_Unknown;
    g_eSpawnMode[client]            = MutinySpawn_Ghost;
    g_iTargetClass[client]          = 0;
    g_iTargetBotUserId[client]      = 0;
    g_iOwnedBotUserId[client]       = 0;
    g_iKillerUserId[client]         = 0;
    g_iDeathCount[client]           = 0;
    g_iMaxSpawns[client]            = 2;
    g_iTankOrigMaxHp[client]        = 0;
    g_fCooldownEnd[client]          = 0.0;
    g_fMutinyEndTime[client]        = 0.0;
    g_bHasSnapshot[client]          = false;
    g_bSnapDualPistol[client]       = false;
    g_bHasPostWeaponBackup[client]  = false;
    g_bPostDualPistol[client]       = false;
    g_iSnapCharacter[client]        = -1;
    g_sSnapModel[client][0]         = '\0';
    g_bHasSafePos[client]           = false;
    g_fLastChargedTime[client]      = 0.0;
    g_iLastChargerUserId[client]    = 0;
    g_bPendingOOBSave[client]       = false;
    g_fBotNextHealCheck[client]     = 0.0;
    g_iBotForceAttackFrames[client] = 0;
}

void ResetAllStates(bool resetCooldown)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        float savedCd = g_fCooldownEnd[i];
        ResetClientState(i);
        if (!resetCooldown)
        {
            g_fCooldownEnd[i] = savedCd;
        }
    }
}

// ============================================================================
// Native Implementations
// ============================================================================
public int Native_IsEnabled(Handle plugin, int numParams)
{
    return IsCoreModeActive();
}

public int Native_CanTurn(Handle plugin, int numParams)
{
    int client             = GetNativeCell(1);
    MutinyReason reason    = view_as<MutinyReason>(GetNativeCell(2));
    int zombieClass        = GetNativeCell(3);
    int maxlen             = GetNativeCell(5);
    bool ignoreOptOut      = view_as<bool>(GetNativeCell(6));
    bool allowDeadSurvivor = view_as<bool>(GetNativeCell(7));

    char deny[192];
    deny[0] = '\0';
    bool ok = InternalCanTurn(client, reason, zombieClass, deny, sizeof(deny), ignoreOptOut, allowDeadSurvivor);
    if (maxlen > 0)
    {
        SetNativeString(4, deny, maxlen);
    }
    return ok;
}

public int Native_RequestTurn(Handle plugin, int numParams)
{
    int client             = GetNativeCell(1);
    MutinyReason reason    = view_as<MutinyReason>(GetNativeCell(2));
    MutinySpawnMode mode   = view_as<MutinySpawnMode>(GetNativeCell(3));
    int zombieClass        = GetNativeCell(4);
    float duration         = GetNativeCell(5);
    int targetBot          = GetNativeCell(6);
    bool ignoreOptOut      = view_as<bool>(GetNativeCell(7));
    bool allowDeadSurvivor = view_as<bool>(GetNativeCell(8));
    int maxSpawnsOverride  = GetNativeCell(9);

    return InternalRequestTurn(client, reason, mode, zombieClass, duration, targetBot, ignoreOptOut, allowDeadSurvivor, maxSpawnsOverride);
}

public int Native_ForceReturn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    MutinyReturnReason reason = view_as<MutinyReturnReason>(GetNativeCell(2));
    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client])
    {
        return false;
    }
    ReturnClientToSurvivor(client, reason);
    return true;
}

public int Native_NotifyPreMutiny(Handle plugin, int numParams)
{
    int client          = GetNativeCell(1);
    MutinyReason reason = view_as<MutinyReason>(GetNativeCell(2));
    int zombieClass     = GetNativeCell(3);
    float delaySeconds  = GetNativeCell(4);

    Call_StartForward(g_fwdOnPreAnnounce);
    Call_PushCell(client);
    Call_PushCell(reason);
    Call_PushCell(zombieClass);
    Call_PushFloat(delaySeconds);
    Call_Finish();
    return 0;
}

public int Native_IsMutinied(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_bIsMutinied[client] : false;
}

public int Native_GetActiveCount(Handle plugin, int numParams)
{
    return GetOccupiedSlotCount();
}

public int Native_GetMaxActiveSlots(Handle plugin, int numParams)
{
    return GetMaxActiveSlots();
}

public int Native_GetEffectiveHumanCount(Handle plugin, int numParams)
{
    return GetEffectiveHumanCount();
}

public any Native_GetRemainingCooldown(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    if (client <= 0 || client > MaxClients) return 0.0;
    float left = g_fCooldownEnd[client] - GetGameTime();
    return (left > 0.0) ? left : 0.0;
}

public int Native_GetClientOptIn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_bOptIn[client] : false;
}

public int Native_SetClientOptIn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    bool optIn = view_as<bool>(GetNativeCell(2));
    if (Mutiny_IsValidHuman(client))
    {
        g_bOptIn[client] = optIn;
        SaveClientOptInPreferences(client);
    }
    return 0;
}

public int Native_GetClientTankOptIn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_bOptInTank[client] : false;
}

public int Native_SetClientTankOptIn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    bool optIn = view_as<bool>(GetNativeCell(2));
    if (Mutiny_IsValidHuman(client))
    {
        g_bOptInTank[client] = optIn;
        SaveClientOptInPreferences(client);
    }
    return 0;
}

public int Native_IsTargetBotReserved(Handle plugin, int numParams)
{
    int bot = GetNativeCell(1);
    if (!Mutiny_IsValidClient(bot)) return false;
    int botUid = GetClientUserId(bot);
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_bIsMutinied[i] && g_iTargetBotUserId[i] == botUid)
        {
            return true;
        }
    }
    return false;
}

public int Native_GetOwnedSurvivorBot(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    if (client <= 0 || client > MaxClients || !g_bIsMutinied[client]) return 0;
    int bot = GetClientOfUserId(g_iOwnedBotUserId[client]);
    return (Mutiny_IsValidClient(bot) && IsFakeClient(bot)) ? bot : 0;
}

public int Native_GetReason(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? view_as<int>(g_eReason[client]) : view_as<int>(MutinyReason_Unknown);
}

public int Native_GetDeathCount(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_iDeathCount[client] : 0;
}

public int Native_GetMaxSpawns(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_iMaxSpawns[client] : 0;
}

public int Native_IsDeadUnrescued(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_bWasDeadUnrescued[client] : false;
}

public int Native_SetKillerUserId(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    int killerUid = GetNativeCell(2);
    if (client > 0 && client <= MaxClients)
    {
        g_iKillerUserId[client] = killerUid;
    }
    return 0;
}

public int Native_GetKillerUserId(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_iKillerUserId[client] : 0;
}

public int Native_IsInSafeRoomBlockZone(Handle plugin, int numParams)
{
    return IsInSafeRoomBlockZone();
}
