// Left4Mutiny Core Submodule: Core State Machine, Return Flow, Arms Refresh & Transition Recovery

// ============================================================================
// Core State Machine Transitions
// ============================================================================
bool IsCoreModeActive()
{
    if (!g_cvEnable.BoolValue || g_bChapterVotePaused)
    {
        return false;
    }
    if (!g_cvEnableCoop.BoolValue && !g_cvEnableRealism.BoolValue)
    {
        return false;
    }
    if (!L4D_HasMapStarted())
    {
        return true;
    }
    if (!L4D2_IsGenericCooperativeMode() || L4D_IsVersusMode())
    {
        return false;
    }
    if (L4D2_IsRealismMode())
    {
        return g_cvEnableRealism.BoolValue;
    }
    return g_cvEnableCoop.BoolValue;
}

void GetModeDisabledReason(int langClient, char[] buf, int maxlen)
{
    int lang = (langClient > 0) ? langClient : LANG_SERVER;
    if (g_bChapterVotePaused)
    {
        FormatEx(buf, maxlen, "%T", "Deny_VotePaused", lang);
        return;
    }
    if (!g_cvEnable.BoolValue || (!g_cvEnableCoop.BoolValue && !g_cvEnableRealism.BoolValue))
    {
        FormatEx(buf, maxlen, "%T", "Deny_Disabled", lang);
        return;
    }
    if (!L4D_HasMapStarted() || !L4D2_IsGenericCooperativeMode() || L4D_IsVersusMode())
    {
        FormatEx(buf, maxlen, "%T", "Deny_ModeOnly", lang);
        return;
    }
    if (L4D2_IsRealismMode() && !g_cvEnableRealism.BoolValue)
    {
        FormatEx(buf, maxlen, "%T", "Deny_RealismDisabled", lang);
        return;
    }
    if (!L4D2_IsRealismMode() && !g_cvEnableCoop.BoolValue)
    {
        FormatEx(buf, maxlen, "%T", "Deny_CoopDisabled", lang);
        return;
    }
    FormatEx(buf, maxlen, "%T", "Deny_Disabled", lang);
}

bool InternalCanTurn(int client, MutinyReason reason, int zombieClass, char[] denyReason, int maxlen, bool ignoreOptOut, bool allowDeadSurvivor)
{
    int lang = (client > 0 && IsClientInGame(client) && !IsFakeClient(client)) ? client : LANG_SERVER;
    if (!IsCoreModeActive())
    {
        GetModeDisabledReason(lang, denyReason, maxlen);
        return false;
    }
    if (!g_bRoundActive || g_bSafeRoomRecalled)
    {
        FormatEx(denyReason, maxlen, "%T", "Deny_RoundNotActive", lang);
        return false;
    }
    if (!Mutiny_IsValidHuman(client))
    {
        FormatEx(denyReason, maxlen, "%T", "Deny_InvalidClient", lang);
        return false;
    }
    if (g_bIsMutinied[client] || g_bReturning[client])
    {
        FormatEx(denyReason, maxlen, "%T", "Deny_AlreadyMutinied", lang);
        return false;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        FormatEx(denyReason, maxlen, "%T", "Deny_SurvivorOnly", lang);
        return false;
    }
    if (!allowDeadSurvivor && !IsPlayerAlive(client))
    {
        FormatEx(denyReason, maxlen, "%T", "Deny_Dead", lang);
        return false;
    }
    if (!ignoreOptOut)
    {
        if (zombieClass == MUTINY_ZC_TANK && !g_bOptInTank[client])
        {
            FormatEx(denyReason, maxlen, "%T", "Deny_TankOptOut", lang);
            return false;
        }
        if (zombieClass != MUTINY_ZC_TANK && !g_bOptIn[client])
        {
            FormatEx(denyReason, maxlen, "%T", "Deny_SIOptOut", lang);
            return false;
        }
    }
    if (!HasTeamLeftStartArea())
    {
        FormatEx(denyReason, maxlen, "%T", "Deny_InStartSafeRoom", lang);
        return false;
    }
    if (IsInSafeRoomBlockZone())
    {
        FormatEx(denyReason, maxlen, "%T", "Deny_NearEndSafeRoom", lang);
        return false;
    }

    int humans = GetEffectiveHumanCount();
    if (zombieClass == MUTINY_ZC_TANK)
    {
        int maxTanks = g_cvTankMaxActive.IntValue;
        if (maxTanks <= 0)
        {
            FormatEx(denyReason, maxlen, "%T", "Deny_TankDisabled", lang);
            return false;
        }
        int activeTanks = GetActiveTankMutinyCount();
        if (activeTanks >= maxTanks)
        {
            FormatEx(denyReason, maxlen, "%T", "Deny_TankCap", lang, activeTanks, maxTanks);
            return false;
        }
        if (humans < g_cvTankMinPlayers.IntValue)
        {
            FormatEx(denyReason, maxlen, "%T", "Deny_TankMinPlayers", lang, g_cvTankMinPlayers.IntValue);
            return false;
        }
    }

    bool tankBypassSlots = (zombieClass == MUTINY_ZC_TANK && g_cvTankBypassSlotLimit.BoolValue);
    if (!tankBypassSlots)
    {
        int maxSlots = GetMaxActiveSlots();
        int occupied = GetOccupiedSlotCount();
        if (occupied >= maxSlots)
        {
            FormatEx(denyReason, maxlen, "%T", "Deny_SlotsFull", lang, occupied, maxSlots);
            return false;
        }
    }

    // Cooldown check (skip for death客串 so dead players aren't blocked from having fun)
    if (reason != MutinyReason_DeathRevenge)
    {
        float cd = g_fCooldownEnd[client] - GetGameTime();
        if (cd > 0.0)
        {
            FormatEx(denyReason, maxlen, "%T", "Deny_Cooldown", lang, RoundToCeil(cd));
            return false;
        }
    }

    return true;
}

bool InternalRequestTurn(int client, MutinyReason reason, MutinySpawnMode mode, int zombieClass, float duration, int targetBot, bool ignoreOptOut, bool allowDeadSurvivor, int maxSpawnsOverride)
{
    char deny[128];
    if (!InternalCanTurn(client, reason, zombieClass, deny, sizeof(deny), ignoreOptOut, allowDeadSurvivor))
    {
        if (deny[0] != '\0')
        {
            PrintToChat(client, "%T %s", "Tag", client, deny);
        }
        return false;
    }

    // Tank & DeathRevenge with duration <= 0.0 are explicitly unlimited (never overridden by default_duration)
    if (duration <= 0.0 && reason != MutinyReason_TankTakeOver && reason != MutinyReason_DeathRevenge)
    {
        duration = g_cvDefaultDuration.FloatValue;
    }

    // Fire Pre-Forward so modules can alter params or veto
    Action res = Plugin_Continue;
    Call_StartForward(g_fwdOnStartPre);
    Call_PushCell(client);
    Call_PushCell(reason);
    Call_PushCellRef(zombieClass);
    Call_PushFloatRef(duration);
    Call_Finish(res);
    if (res >= Plugin_Handled)
    {
        return false;
    }

    return StartMutinyBypassChecks(client, reason, mode, zombieClass, duration, targetBot, maxSpawnsOverride);
}

bool StartMutinyBypassChecks(int client, MutinyReason reason, MutinySpawnMode mode, int zombieClass, float duration, int targetBot, int maxSpawnsOverride)
{
    bool wasDead = !IsPlayerAlive(client);
    g_bIsMutinied[client]       = true;
    g_bReturning[client]        = false;
    g_bWasDeadUnrescued[client] = wasDead;
    g_bHpScaledThisLife[client] = false;
    g_eReason[client]           = reason;
    g_eSpawnMode[client]        = mode;
    g_iTargetClass[client]      = zombieClass;
    g_iTargetBotUserId[client]  = (targetBot > 0 && Mutiny_IsValidClient(targetBot)) ? GetClientUserId(targetBot) : 0;
    g_iOwnedBotUserId[client]   = 0;
    g_iDeathCount[client]       = 0;
    g_iMaxSpawns[client]        = (maxSpawnsOverride > 0) ? maxSpawnsOverride : g_cvMaxSpawns.IntValue;
    g_iTankOrigMaxHp[client]    = 0;

    // Remove any survivor highlight ornament attached to this player BEFORE leaving Team 2
    DestroySurvivorGlowFor(client);

    // Enable all-bot protection BEFORE leaving Team 2
    EnableServerProtection();

    if (!wasDead)
    {
        TakeSurvivorSnapshot(client);
        // Replace alive survivor with bot and capture exact Bot UserID via player_bot_replace
        g_bExpectingBotReplace[client] = true;
        L4D_ReplaceWithBot(client);
    }
    else
    {
        g_bHasSnapshot[client] = false;
        g_bExpectingBotReplace[client] = true;
        // Move dead survivor through Spectator first so client HUD cleanly resets before entering Team 3
        ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);
    }

    // Start overall duration timer if configured
    delete g_hDurationTimer[client];
    if (duration > 0.0)
    {
        g_fMutinyEndTime[client] = GetGameTime() + duration;
        g_hDurationTimer[client] = CreateTimer(duration, Timer_MutinyTimeout, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
    }
    else
    {
        g_fMutinyEndTime[client] = 0.0;
    }

    // Staged transition (Team 1 -> 0.15s -> Team 3 -> 0.15s -> Ghost/Tank) guarantees Infected HUD loads cleanly
    CreateTimer(0.15, Timer_EnterInfectedStep1, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);

    Call_StartForward(g_fwdOnStartPost);
    Call_PushCell(client);
    Call_PushCell(reason);
    Call_PushCell(zombieClass);
    Call_PushFloat(duration);
    Call_Finish();

    return true;
}

public Action Timer_EnterInfectedStep1(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }

    // Fallback capture in case player_bot_replace event was missed/suppressed by another plugin
    if (g_iOwnedBotUserId[client] == 0 && !g_bWasDeadUnrescued[client])
    {
        int clientUid = GetClientUserId(client);
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && IsFakeClient(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR)
            {
                if (GetEntProp(i, Prop_Send, "m_humanSpectatorUserID") == clientUid)
                {
                    g_iOwnedBotUserId[client] = GetClientUserId(i);
                    break;
                }
            }
        }
    }
    if (g_iOwnedBotUserId[client] > 0 && !g_bWasDeadUnrescued[client])
    {
        int ownedBot = GetClientOfUserId(g_iOwnedBotUserId[client]);
        SyncOwnedBotWeaponsFromSnapshot(client, ownedBot);
    }
    CancelClientMenu(client);
    EnsureTeam3SlotHeadroom(1);
    ChangeClientTeam(client, MUTINY_TEAM_INFECTED);
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
    ApplyClientVersusModeVisuals(client);

    // Wait 0.15s so the client receives the Team 3 snapshot and switches UI to Infected HUD BEFORE spawning
    CreateTimer(0.15, Timer_EnterInfectedStep2, userid, TIMER_FLAG_NO_MAPCHANGE);
    return Plugin_Stop;
}

public Action Timer_EnterInfectedStep2(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    g_bExpectingBotReplace[client] = false;
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED)
    {
        EnsureTeam3SlotHeadroom(1);
        ChangeClientTeam(client, MUTINY_TEAM_INFECTED);
    }

    if (g_eSpawnMode[client] == MutinySpawn_TakeOverBot)
    {
        int targetBot = GetClientOfUserId(g_iTargetBotUserId[client]);
        if (Mutiny_IsValidClient(targetBot) && IsFakeClient(targetBot) && GetClientTeam(targetBot) == MUTINY_TEAM_INFECTED && IsPlayerAlive(targetBot) && !L4D_IsPlayerIncapacitated(targetBot))
        {
            L4D_TakeOverZombieBot(client, targetBot);
            SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
            SetClientViewEntity(client, client);
            RequestFrame(Frame_ApplyInfectedHealth, userid);
            CreateTimer(0.25, Timer_VerifyTankNotStuck, userid, TIMER_FLAG_NO_MAPCHANGE);
            RestoreZMaxPlayerZombiesIfSafe();
            return Plugin_Stop;
        }
        // Target bot died before takeover completed -> safely return player
        ReturnClientToSurvivor(client, MutinyReturn_TankDead);
        return Plugin_Stop;
    }

    int zc = g_iTargetClass[client];
    if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
    {
        zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        g_iTargetClass[client] = zc;
    }

    EnterGhostStateSafely(client, zc);

    if (g_eSpawnMode[client] == MutinySpawn_Direct)
    {
        SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);
        g_bAllowPluginMaterialize[client] = true;
        L4D_MaterializeFromGhost(client);
        g_bAllowPluginMaterialize[client] = false;
        RequestFrame(Frame_ApplyInfectedHealth, userid);
    }
    return Plugin_Stop;
}

void StartGhostTimeoutTimer(int client)
{
    delete g_hGhostTimer[client];
    float gt = g_cvGhostTimeout.FloatValue;
    if (gt > 0.0)
    {
        g_hGhostTimer[client] = CreateTimer(gt, Timer_GhostTimeout, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
    }
}

public Action Timer_GhostTimeout(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Stop;
    }
    g_hGhostTimer[client] = null;

    if (!g_bRoundActive || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    if (GetClientTeam(client) == MUTINY_TEAM_INFECTED && GetEntProp(client, Prop_Send, "m_isGhost") == 1)
    {
        if (g_cvGhostTimeoutAction.IntValue == 0)
        {
            // Action 0: Auto-deploy at a valid hidden spawn spot so player doesn't get kicked back unexpectedly
            int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
            float spawnPos[3];
            int refSurvivor = FindRandomAliveSurvivor();
            if (FindGhostSpawnNearSurvivor(refSurvivor, zc, spawnPos))
            {
                TeleportEntity(client, spawnPos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
            }
            SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);
            g_bAllowPluginMaterialize[client] = true;
            L4D_MaterializeFromGhost(client);
            g_bAllowPluginMaterialize[client] = false;
            Mutiny_PrintToChatTag(client, "%t", "Core_GhostTimeoutSpawned");
            RequestFrame(Frame_ApplyInfectedHealth, userid);
        }
        else
        {
            Mutiny_PrintToChatTag(client, "%t", "Core_GhostTimeoutReturned");
            ReturnClientToSurvivor(client, MutinyReturn_GhostTimeout);
        }
    }
    return Plugin_Stop;
}

public Action Timer_MutinyTimeout(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Stop;
    }
    g_hDurationTimer[client] = null;

    if (!g_bRoundActive || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    // If dead survivor is still unrescued and infinite-dead is enabled, extend cleanly instead of stranding
    if (g_bWasDeadUnrescued[client] && g_cvInfiniteDeadBeforeRescue.BoolValue)
    {
        return Plugin_Stop;
    }
    ReturnClientToSurvivor(client, MutinyReturn_Timeout);
    return Plugin_Stop;
}

void ReturnClientToSurvivor(int client, MutinyReturnReason returnReason)
{
    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }

    g_bReturning[client] = true;
    ClearClientTimers(client);

    // Destroy all survivor glow ornaments BEFORE leaving Team 3 so the client receives explicit entity deletion
    // packets instead of freezing dormant prop_dynamic_ornament glows in place via SetTransmit suppression.
    DestroyAllSurvivorGlows();

    // Restore client's mp_gamemode back to coop/realism BEFORE leaving Team 3 & taking over the Survivor bot
    // so the client processes the Survivor takeover & viewmodel creation in the real gamemode.
    RestoreClientGameMode(client);

    // Handle active infected body cleanly before leaving Team 3
    bool shouldRestoreAITankStats = false;
    int savedTankOrigMaxHp = g_iTankOrigMaxHp[client];
    float savedTankHpRatio = 1.0;
    float savedTankPos[3];

    bool killedFirst = false;

    if (GetClientTeam(client) == MUTINY_TEAM_INFECTED && IsPlayerAlive(client))
    {
        bool isGhost = (GetEntProp(client, Prop_Send, "m_isGhost") == 1);
        int zc = GetEntProp(client, Prop_Send, "m_zombieClass");

        if (isGhost)
        {
            SetEntProp(client, Prop_Send, "m_isGhost", 0);
            L4D_State_Transition(client, STATE_OBSERVER_MODE);
            killedFirst = true;
        }
        else
        {
            // Tank hand-to-AI / timeout / manual / admin return hands Tank back to AI smoothly & restores original AI stats
            bool handTankToAI = (zc == MUTINY_ZC_TANK && returnReason != MutinyReturn_SafeRoomAllIn && returnReason != MutinyReturn_RoundEnd);
            if (handTankToAI)
            {
                if (savedTankOrigMaxHp > 0)
                {
                    int curHp = GetClientHealth(client);
                    int curMax = GetEntProp(client, Prop_Data, "m_iMaxHealth");
                    if (curMax > 0 && curHp > 0)
                    {
                        savedTankHpRatio = float(curHp) / float(curMax);
                        if (savedTankHpRatio > 1.0) savedTankHpRatio = 1.0;
                        GetClientAbsOrigin(client, savedTankPos);
                        shouldRestoreAITankStats = true;
                    }
                }
            }
            else
            {
                ForcePlayerSuicide(client);
                killedFirst = true;
            }
        }
    }

    if (shouldRestoreAITankStats)
    {
        DataPack tankDp = new DataPack();
        tankDp.WriteCell(savedTankOrigMaxHp);
        tankDp.WriteFloat(savedTankHpRatio);
        tankDp.WriteFloat(savedTankPos[0]);
        tankDp.WriteFloat(savedTankPos[1]);
        tankDp.WriteFloat(savedTankPos[2]);
        CreateTimer(0.15, Timer_RestoreAITankStats, tankDp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
    }

    // If we just killed an alive SI (potentially pinning a survivor), wait 1 frame before ChangeClientTeam to prevent crash
    if (killedFirst)
    {
        DataPack leaveDp = new DataPack();
        leaveDp.WriteCell(GetClientUserId(client));
        leaveDp.WriteCell(view_as<int>(returnReason));
        RequestFrame(Frame_FinishLeaveInfected, leaveDp);
        return;
    }

    // Clean up any held Tank rock & leftover infected ability BEFORE leaving Team 3
    // (Prevents survivor from getting stuck inside an orphaned/parented tank_rock or frozen mid-throw!)
    CleanupOwnedTankRocks(client);
    CleanupCustomAbility(client);
    ResetReturnedSurvivorMovement(client);

    // Move to Spectator first with clean snapshot spacing so HUD switches back to Survivor HUD reliably
    CancelClientMenu(client);
    ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);

    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(client));
    dp.WriteCell(view_as<int>(returnReason));
    CreateTimer(0.15, Timer_RestoreSurvivorStep1, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

public void Frame_FinishLeaveInfected(DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    MutinyReturnReason returnReason = view_as<MutinyReturnReason>(dp.ReadCell());
    delete dp;

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client))
    {
        CheckAndRestoreProtection();
        return;
    }

    CleanupOwnedTankRocks(client);
    CleanupCustomAbility(client);
    ResetReturnedSurvivorMovement(client);
    CancelClientMenu(client);
    ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);

    DataPack nextDp = new DataPack();
    nextDp.WriteCell(userid);
    nextDp.WriteCell(view_as<int>(returnReason));
    CreateTimer(0.15, Timer_RestoreSurvivorStep1, nextDp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

void ClearBotSpectatorBinding(int bot)
{
    SetEntProp(bot, Prop_Send, "m_humanSpectatorUserID", 0);
    if (HasEntProp(bot, Prop_Send, "m_humanSpectatorEntIndex"))
    {
        SetEntProp(bot, Prop_Send, "m_humanSpectatorEntIndex", -1);
    }
}

bool IsBotOwnedByIdleHuman(int bot, int excludeClient = 0)
{
    if (!Mutiny_IsValidClient(bot) || !IsFakeClient(bot) || GetClientTeam(bot) != MUTINY_TEAM_SURVIVOR)
    {
        return false;
    }
    int specUid = GetEntProp(bot, Prop_Send, "m_humanSpectatorUserID");
    if (specUid <= 0)
    {
        return false;
    }
    int specClient = GetClientOfUserId(specUid);
    if (specClient == excludeClient)
    {
        return false;
    }
    return (Mutiny_IsValidHuman(specClient) && GetClientTeam(specClient) == MUTINY_TEAM_SPECTATOR && !g_bIsMutinied[specClient]);
}

bool HasAnyIdleHumanSurvivor(int excludeClient = 0)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsBotOwnedByIdleHuman(i, excludeClient))
        {
            return true;
        }
    }
    return false;
}

bool TryTakeOverSurvivorBot(int client, int bot)
{
    if (!Mutiny_IsValidHuman(client) || !Mutiny_IsValidClient(bot) || !IsFakeClient(bot) || GetClientTeam(bot) != MUTINY_TEAM_SURVIVOR)
    {
        return false;
    }
    // NEVER steal a bot that belongs to an IDLE human survivor!
    if (IsBotOwnedByIdleHuman(bot, client))
    {
        return false;
    }

    // Tier 1A: Team 0 (Unassigned, as documented in left4dhooks.inc) -> clear spec props -> L4D_SetHumanSpec -> L4D_TakeOverBot
    ChangeClientTeam(client, 0);
    ClearBotSpectatorBinding(bot);
    L4D_SetHumanSpec(bot, client);
    L4D_TakeOverBot(client);

    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        return true;
    }

    // Tier 1B: Team 1 (Spectator) -> clear spec props -> L4D_SetHumanSpec -> L4D_TakeOverBot
    if (GetClientTeam(client) != MUTINY_TEAM_SPECTATOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);
    }
    ClearBotSpectatorBinding(bot);
    L4D_SetHumanSpec(bot, client);
    L4D_TakeOverBot(client);

    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        return true;
    }

    // Tier 1C: Only use engine "jointeam 2" when NO IDLE human survivor exists (jointeam 2 can bump IDLE players!)
    if (!HasAnyIdleHumanSurvivor(client))
    {
        ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);
        ClearBotSpectatorBinding(bot);
        L4D_SetHumanSpec(bot, client);
        FakeClientCommand(client, "jointeam 2");
    }

    return (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR);
}

void ReturnDeadPlayerToSpectator(int client, int ownedBot, MutinyReturnReason returnReason)
{
    if (GetClientTeam(client) != MUTINY_TEAM_SPECTATOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);
    }
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);

    // If their dead survivor bot still exists and isn't owned by an IDLE human, bind spectator reference
    // so they can cleanly take over if teammates rescue/defib that bot later, while staying in Spectator now.
    if (Mutiny_IsValidClient(ownedBot) && IsFakeClient(ownedBot) && GetClientTeam(ownedBot) == MUTINY_TEAM_SURVIVOR
        && !IsPlayerAlive(ownedBot) && !IsBotOwnedByIdleHuman(ownedBot, client))
    {
        ClearBotSpectatorBinding(ownedBot);
        L4D_SetHumanSpec(ownedBot, client);
    }

    if (returnReason != MutinyReturn_RoundEnd && returnReason != MutinyReturn_Disconnect)
    {
        Mutiny_PrintToChatTag(client, "%t", "Core_ReturnedDeadToSpec");
    }
    FinalizeReturn(client, returnReason);
}

public Action Timer_RestoreSurvivorStep1(Handle timer, DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    MutinyReturnReason returnReason = view_as<MutinyReturnReason>(dp.ReadCell());

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client))
    {
        CheckAndRestoreProtection();
        return Plugin_Stop;
    }

    // Check if the player's original survivor is dead / waiting for rescue -> switch cleanly to Spectator!
    int ownedBot = GetClientOfUserId(g_iOwnedBotUserId[client]);
    if (Mutiny_IsValidClient(ownedBot) && IsFakeClient(ownedBot) && GetClientTeam(ownedBot) == MUTINY_TEAM_SURVIVOR && !IsPlayerAlive(ownedBot))
    {
        g_bWasDeadUnrescued[client] = true;
    }

    if (g_bWasDeadUnrescued[client])
    {
        ReturnDeadPlayerToSpectator(client, ownedBot, returnReason);
        return Plugin_Stop;
    }

    // If player already returned to Survivor team (e.g. via engine auto-takeover), verify weapons & position before finalizing!
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
        SetClientViewEntity(client, client);
        if (IsPlayerAlive(client))
        {
            CopySnapshotToPostWeaponBackup(client);
            EnsureValidSurvivorCharacterImmediate(client);
            EnsureReturnedSurvivorNotAtStart(client, false, NULL_VECTOR);
            EnsureReturnedSurvivorWeapons(client, false);
            float curPos[3];
            GetClientAbsOrigin(client, curPos);
            SchedulePostReturnPosCheck(client, curPos);
        }
        FinalizeReturn(client, returnReason);
        return Plugin_Stop;
    }

    int bot = FindBestReturnBot(client);
    if (Mutiny_IsValidClient(bot) && IsFakeClient(bot) && GetClientTeam(bot) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(bot))
    {
        float botPos[3];
        GetClientAbsOrigin(bot, botPos);
        // Merge current bot's live weapons into snapshot (preserving original primary/secondary if bot lost them)
        MergeBotWeaponsIntoSnapshot(client, bot);
        CopySnapshotToPostWeaponBackup(client);

        if (TryTakeOverSurvivorBot(client, bot))
        {
            LogMessage("[Left4Mutiny] Restored %N via direct bot takeover (ownedBot=%d, usedBot=%d, alive=%d, hp=%d)",
                client, ownedBot, bot, IsPlayerAlive(client) ? 1 : 0, GetClientHealth(client));
            SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
            SetClientViewEntity(client, client);
            if (IsPlayerAlive(client))
            {
                EnsureValidSurvivorCharacterImmediate(client);
                bool drifted = EnsureReturnedSurvivorNotAtStart(client, true, botPos);
                EnsureReturnedSurvivorWeapons(client, drifted);
                SchedulePostReturnPosCheck(client, botPos);
            }
            FinalizeReturn(client, returnReason);
            return Plugin_Stop;
        }

        // Wait 0.15s for Tier 1C (jointeam 2) or retry takeover in Step 2
        DataPack dp2 = new DataPack();
        dp2.WriteCell(userid);
        dp2.WriteCell(view_as<int>(returnReason));
        dp2.WriteCell(GetClientUserId(bot));
        dp2.WriteFloat(botPos[0]);
        dp2.WriteFloat(botPos[1]);
        dp2.WriteFloat(botPos[2]);
        CreateTimer(0.15, Timer_RestoreSurvivorStep2, dp2, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
        return Plugin_Stop;
    }

    // No alive bot found (e.g. kicked by third-party multiplayer bot plugin) -> staged respawn + delayed snapshot restore
    LogMessage("[Left4Mutiny] No alive bot for %N (ownedBot=%d, foundBot=%d) -> using staged snapshot fallback",
        client, ownedBot, bot);
    CopySnapshotToPostWeaponBackup(client);
    FallbackRestoreSurvivor(client, returnReason);
    return Plugin_Stop;
}

public Action Timer_RestoreSurvivorStep2(Handle timer, DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    MutinyReturnReason returnReason = view_as<MutinyReturnReason>(dp.ReadCell());
    int savedBotUid = dp.ReadCell();
    float savedBotPos[3];
    savedBotPos[0] = dp.ReadFloat();
    savedBotPos[1] = dp.ReadFloat();
    savedBotPos[2] = dp.ReadFloat();

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client))
    {
        CheckAndRestoreProtection();
        return Plugin_Stop;
    }

    // First check: did Tier 1C (jointeam 2) or engine takeover already put player into their Survivor bot?
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(client))
    {
        LogMessage("[Left4Mutiny] Restored %N via async bot takeover (hp=%d)", client, GetClientHealth(client));
        SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
        SetClientViewEntity(client, client);
        EnsureValidSurvivorCharacterImmediate(client);
        bool drifted = EnsureReturnedSurvivorNotAtStart(client, true, savedBotPos);
        EnsureReturnedSurvivorWeapons(client, drifted);
        SchedulePostReturnPosCheck(client, savedBotPos);
        FinalizeReturn(client, returnReason);
        return Plugin_Stop;
    }

    // Retry takeover once more with saved bot or best available alive bot
    int bot = GetClientOfUserId(savedBotUid);
    if (!Mutiny_IsValidClient(bot) || !IsFakeClient(bot) || GetClientTeam(bot) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(bot))
    {
        bot = FindBestReturnBot(client);
    }

    if (Mutiny_IsValidClient(bot) && IsFakeClient(bot) && GetClientTeam(bot) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(bot))
    {
        GetClientAbsOrigin(bot, savedBotPos);
        MergeBotWeaponsIntoSnapshot(client, bot);
        CopySnapshotToPostWeaponBackup(client);
        if (TryTakeOverSurvivorBot(client, bot) && IsPlayerAlive(client))
        {
            LogMessage("[Left4Mutiny] Restored %N via step2 bot takeover (bot=%d, hp=%d)", client, bot, GetClientHealth(client));
            SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
            SetClientViewEntity(client, client);
            EnsureValidSurvivorCharacterImmediate(client);
            bool drifted = EnsureReturnedSurvivorNotAtStart(client, true, savedBotPos);
            EnsureReturnedSurvivorWeapons(client, drifted);
            SchedulePostReturnPosCheck(client, savedBotPos);
            FinalizeReturn(client, returnReason);
            return Plugin_Stop;
        }
    }

    LogMessage("[Left4Mutiny] Step2 bot takeover failed for %N (team=%d, alive=%d, bot=%d) -> staged snapshot fallback",
        client, GetClientTeam(client), IsPlayerAlive(client) ? 1 : 0, bot);
    CopySnapshotToPostWeaponBackup(client);
    FallbackRestoreSurvivor(client, returnReason);
    return Plugin_Stop;
}

void FallbackRestoreSurvivor(int client, MutinyReturnReason returnReason)
{
    if (g_bWasDeadUnrescued[client])
    {
        int ownedBot = GetClientOfUserId(g_iOwnedBotUserId[client]);
        ReturnDeadPlayerToSpectator(client, ownedBot, returnReason);
        return;
    }

    // Snapshot all currently IDLE human survivors' bot bindings before ChangeClientTeam(2)
    // so we can immediately restore any IDLE binding if the engine tries to disturb it.
    int idleHumans[MAXPLAYERS + 1];
    int idleBots[MAXPLAYERS + 1];
    int idleCount = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsBotOwnedByIdleHuman(i, client))
        {
            int specClient = GetClientOfUserId(GetEntProp(i, Prop_Send, "m_humanSpectatorUserID"));
            if (Mutiny_IsValidHuman(specClient))
            {
                idleHumans[idleCount] = GetClientUserId(specClient);
                idleBots[idleCount] = GetClientUserId(i);
                idleCount++;
            }
        }
    }

    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SURVIVOR);
    }
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
    SetClientViewEntity(client, client);

    // Re-assert IDLE human -> bot bindings immediately if still intact
    for (int k = 0; k < idleCount; k++)
    {
        int idleH = GetClientOfUserId(idleHumans[k]);
        int idleB = GetClientOfUserId(idleBots[k]);
        if (Mutiny_IsValidHuman(idleH) && GetClientTeam(idleH) == MUTINY_TEAM_SPECTATOR
            && Mutiny_IsValidClient(idleB) && IsFakeClient(idleB) && GetClientTeam(idleB) == MUTINY_TEAM_SURVIVOR)
        {
            if (GetEntProp(idleB, Prop_Send, "m_humanSpectatorUserID") != idleHumans[k])
            {
                L4D_SetHumanSpec(idleB, idleH);
            }
        }
    }

    // Staged respawn -> wait 0.15s so engine default spawn/loadout finishes BEFORE applying saved HP & weapons!
    if (!IsPlayerAlive(client))
    {
        L4D_RespawnPlayer(client, false);
    }

    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(client));
    dp.WriteCell(view_as<int>(returnReason));
    CreateTimer(0.15, Timer_FallbackApplySnapshot, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

public Action Timer_FallbackApplySnapshot(Handle timer, DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    MutinyReturnReason returnReason = view_as<MutinyReturnReason>(dp.ReadCell());

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client))
    {
        CheckAndRestoreProtection();
        return Plugin_Stop;
    }

    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SURVIVOR);
    }
    if (!g_bWasDeadUnrescued[client] && !IsPlayerAlive(client))
    {
        L4D_RespawnPlayer(client, false);
    }

    if (!g_bWasDeadUnrescued[client] && IsPlayerAlive(client))
    {
        CopySnapshotToPostWeaponBackup(client);
        RestoreSurvivorIdentity(client);
        if (g_bHasSnapshot[client])
        {
            ApplySurvivorSnapshot(client);
        }
        EnsureReturnedSurvivorWeapons(client, true);
        // ALWAYS teleport fallback-respawned survivor to their team (even if g_bHasSnapshot is false, e.g. rescued dead player!)
        float destPos[3];
        if (TeleportReturnedSurvivorToTeam(client, g_bHasSnapshot[client], g_vSnapOrigin[client], destPos))
        {
            SchedulePostReturnPosCheck(client, destPos);
        }
    }

    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
    SetClientViewEntity(client, client);
    FinalizeReturn(client, returnReason);
    return Plugin_Stop;
}

int FindBestAliveTeammateForTeleport(int client)
{
    int bestStanding = 0;
    float bestStandingScore = -999999.0;
    int bestIncap = 0;
    float bestIncapScore = -999999.0;

    float pos[3];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == client || !IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        float score = L4D2Direct_GetFlowDistance(i);
        // Custom-map fallback: if flow distance is invalid/uncomputed, score by distance from round start origin
        if (score <= 0.0 && g_bHasRoundStartOrigin)
        {
            GetClientAbsOrigin(i, pos);
            score = GetVectorDistance(pos, g_vRoundStartOrigin);
        }

        if (!L4D_IsPlayerIncapacitated(i))
        {
            if (bestStanding == 0 || score > bestStandingScore)
            {
                bestStanding = i;
                bestStandingScore = score;
            }
        }
        else
        {
            if (bestIncap == 0 || score > bestIncapScore)
            {
                bestIncap = i;
                bestIncapScore = score;
            }
        }
    }
    return (bestStanding > 0) ? bestStanding : bestIncap;
}

bool TeleportReturnedSurvivorToTeam(int client, bool hasFallbackPos, const float fallbackPos[3], float outDestPos[3])
{
    int mate = FindBestAliveTeammateForTeleport(client);
    if (mate > 0)
    {
        GetClientAbsOrigin(mate, outDestPos);
        outDestPos[2] += 10.0;
    }
    else if (hasFallbackPos)
    {
        outDestPos[0] = fallbackPos[0];
        outDestPos[1] = fallbackPos[1];
        outDestPos[2] = fallbackPos[2] + 10.0;
    }
    else
    {
        return false;
    }

    TeleportEntity(client, outDestPos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
    return true;
}

bool EnsureReturnedSurvivorNotAtStart(int client, bool hasExpectedPos, const float expectedPos[3])
{
    float curPos[3];
    GetClientAbsOrigin(client, curPos);

    if (hasExpectedPos)
    {
        if (GetVectorDistance(curPos, expectedPos) > 350.0)
        {
            float dest[3];
            dest[0] = expectedPos[0];
            dest[1] = expectedPos[1];
            dest[2] = expectedPos[2] + 10.0;
            TeleportEntity(client, dest, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
            LogMessage("[Left4Mutiny] Corrected post-return spawn-point drift for %N -> expected bot pos", client);
            return true;
        }
    }

    // Also guard against engine spawning survivor inside the starting saferoom while teammates have moved on
    if (L4D_HasMapStarted() && HasTeamLeftStartArea() && L4D_IsInFirstCheckpoint(client))
    {
        int mate = FindBestAliveTeammateForTeleport(client);
        if (mate > 0 && !L4D_IsInFirstCheckpoint(mate))
        {
            float matePos[3];
            GetClientAbsOrigin(mate, matePos);
            if (GetVectorDistance(curPos, matePos) > 500.0)
            {
                matePos[2] += 10.0;
                TeleportEntity(client, matePos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
                LogMessage("[Left4Mutiny] Corrected saferoom-start respawn for %N -> teleported to %N", client, mate);
                return true;
            }
        }
    }
    return false;
}

void SchedulePostReturnPosCheck(int client, const float expectedPos[3])
{
    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(client));
    dp.WriteFloat(expectedPos[0]);
    dp.WriteFloat(expectedPos[1]);
    dp.WriteFloat(expectedPos[2]);
    CreateTimer(0.25, Timer_PostReturnPosCheck, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

public Action Timer_PostReturnPosCheck(Handle timer, DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    float expectedPos[3];
    expectedPos[0] = dp.ReadFloat();
    expectedPos[1] = dp.ReadFloat();
    expectedPos[2] = dp.ReadFloat();

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || g_bIsMutinied[client])
    {
        if (client > 0 && client <= MaxClients)
        {
            g_bHasPostWeaponBackup[client] = false;
        }
        return Plugin_Stop;
    }
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(client))
    {
        ResetReturnedSurvivorMovement(client);
        bool drifted = EnsureReturnedSurvivorNotAtStart(client, true, expectedPos);
        EnsureReturnedSurvivorWeapons(client, drifted);
        RefreshSurvivorViewModelArms(client);
    }
    g_bHasPostWeaponBackup[client] = false;
    return Plugin_Stop;
}

void ClearViewModelNoDraw(int client)
{
    if (!HasEntProp(client, Prop_Send, "m_hViewModel"))
    {
        return;
    }

    for (int idx = 0; idx < 2; idx++)
    {
        int vm = GetEntPropEnt(client, Prop_Send, "m_hViewModel", idx);
        if (vm > MaxClients && IsValidEntity(vm) && HasEntProp(vm, Prop_Send, "m_fEffects"))
        {
            int eff = GetEntProp(vm, Prop_Send, "m_fEffects");
            if (eff & 32)
            {
                SetEntProp(vm, Prop_Send, "m_fEffects", eff & ~32);
                ChangeEdictState(vm, 0);
            }
        }
    }
}

int ResolveValidSurvivorCharacter(int client)
{
    int curChar = GetEntProp(client, Prop_Send, "m_survivorCharacter");
    if (curChar >= 0 && curChar <= 7)
    {
        return curChar;
    }

    // Prefer the exact pre-mutiny character ID captured while the player was a healthy Survivor
    // (works accurately on both L4D2 and L4D1 campaigns)
    if (g_iSnapCharacter[client] >= 0 && g_iSnapCharacter[client] <= 7)
    {
        return g_iSnapCharacter[client];
    }

    // Fallback: derive from current survivor model path
    char mdl[128];
    GetClientModel(client, mdl, sizeof(mdl));
    if (StrContains(mdl, "gambler", false) != -1)   return 0;
    if (StrContains(mdl, "producer", false) != -1)  return 1;
    if (StrContains(mdl, "coach", false) != -1)     return 2;
    if (StrContains(mdl, "mechanic", false) != -1)  return 3;
    if (StrContains(mdl, "namvet", false) != -1)    return 4;
    if (StrContains(mdl, "teenangst", false) != -1) return 5;
    if (StrContains(mdl, "biker", false) != -1)     return 6;
    if (StrContains(mdl, "manager", false) != -1)   return 7;

    return 0;
}

void EnsureValidSurvivorCharacterImmediate(int client)
{
    if (!Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(client))
    {
        return;
    }

    int curChar = GetEntProp(client, Prop_Send, "m_survivorCharacter");
    int realChar = ResolveValidSurvivorCharacter(client);
    if (curChar != realChar)
    {
        SetEntProp(client, Prop_Send, "m_survivorCharacter", realChar);
        char curModel[128];
        GetClientModel(client, curModel, sizeof(curModel));
        if (curModel[0] != '\0')
        {
            SetEntityModel(client, curModel);
        }
        RequestFrame(Frame_ReEquipActiveWeapon, GetClientUserId(client));
    }
}

void ReEquipActiveWeapon(int client)
{
    if (!Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR
        || !IsPlayerAlive(client) || L4D_IsPlayerIncapacitated(client))
    {
        return;
    }

    int activeWep = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon");
    if (activeWep > MaxClients && IsValidEntity(activeWep))
    {
        RemovePlayerItem(client, activeWep);
        EquipPlayerWeapon(client, activeWep);
    }
}

public void Frame_ReEquipActiveWeapon(any userid)
{
    int client = GetClientOfUserId(userid);
    if (g_bRoundActive && Mutiny_IsValidHuman(client) && !g_bIsMutinied[client])
    {
        ReEquipActiveWeapon(client);
    }
}

void RefreshSurvivorViewModelArms(int client)
{
    if (!Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(client))
    {
        return;
    }

    if (HasEntProp(client, Prop_Send, "m_isGhost") && GetEntProp(client, Prop_Send, "m_isGhost") != 0)
    {
        SetEntProp(client, Prop_Send, "m_isGhost", 0);
    }
    ClearViewModelNoDraw(client);

    // Fix the root cause of missing first-person survivor arms after returning from Team 3:
    // Entering Team 3 sets m_survivorCharacter = 8 (invalid), and L4D_TakeOverBot leaves it at 8,
    // causing client.dll to fail CharacterViewmodelAddon lookup and render no arms!
    int curChar = GetEntProp(client, Prop_Send, "m_survivorCharacter");
    int realChar = ResolveValidSurvivorCharacter(client);
    if (curChar != realChar)
    {
        SetEntProp(client, Prop_Send, "m_survivorCharacter", realChar);
        char curModel[128];
        GetClientModel(client, curModel, sizeof(curModel));
        if (curModel[0] != '\0')
        {
            SetEntityModel(client, curModel);
        }
        RequestFrame(Frame_ReEquipActiveWeapon, GetClientUserId(client));
    }
}

void CleanupOwnedTankRocks(int client)
{
    if (client <= 0 || client > MaxClients)
    {
        return;
    }

    int ability = (IsClientInGame(client) && HasEntProp(client, Prop_Send, "m_customAbility"))
        ? GetEntPropEnt(client, Prop_Send, "m_customAbility") : -1;

    int ent = -1;
    float vel[3];
    while ((ent = FindEntityByClassname(ent, "tank_rock")) != -1)
    {
        if (!IsValidEntity(ent))
        {
            continue;
        }

        int parent = HasEntProp(ent, Prop_Data, "m_hMoveParent") ? GetEntPropEnt(ent, Prop_Data, "m_hMoveParent") : -1;
        if (parent == client || (ability > MaxClients && parent == ability))
        {
            AcceptEntityInput(ent, "ClearParent");
            RemoveEntity(ent);
            continue;
        }

        int owner = HasEntProp(ent, Prop_Send, "m_hOwnerEntity") ? GetEntPropEnt(ent, Prop_Send, "m_hOwnerEntity") : -1;
        int thrower = HasEntProp(ent, Prop_Send, "m_hThrower") ? GetEntPropEnt(ent, Prop_Send, "m_hThrower") : -1;
        bool belongsToClient = (owner == client || thrower == client || (ability > MaxClients && (owner == ability || thrower == ability)));
        if (belongsToClient)
        {
            vel[0] = vel[1] = vel[2] = 0.0;
            if (HasEntProp(ent, Prop_Data, "m_vecAbsVelocity"))
            {
                GetEntPropVector(ent, Prop_Data, "m_vecAbsVelocity", vel);
            }
            else if (HasEntProp(ent, Prop_Send, "m_vecVelocity"))
            {
                GetEntPropVector(ent, Prop_Send, "m_vecVelocity", vel);
            }
            // Only remove unthrown / held / stationary rocks (do not delete a rock already flying through the air)
            if (GetVectorLength(vel) < 100.0 || GetEntityMoveType(ent) == MOVETYPE_NONE)
            {
                AcceptEntityInput(ent, "ClearParent");
                RemoveEntity(ent);
            }
        }
    }
}

void ResetReturnedSurvivorMovement(int client)
{
    if (!Mutiny_IsValidClient(client))
    {
        return;
    }

    CleanupOwnedTankRocks(client);

    if (IsPlayerAlive(client))
    {
        if (GetEntityMoveType(client) == MOVETYPE_NONE)
        {
            SetEntityMoveType(client, MOVETYPE_WALK);
        }
        int flags = GetEntityFlags(client);
        if (flags & (FL_FROZEN | FL_ATCONTROLS))
        {
            SetEntityFlags(client, flags & ~(FL_FROZEN | FL_ATCONTROLS));
        }
        if (HasEntProp(client, Prop_Send, "m_flLaggedMovementValue"))
        {
            float lm = GetEntPropFloat(client, Prop_Send, "m_flLaggedMovementValue");
            if (lm < 0.5)
            {
                SetEntPropFloat(client, Prop_Send, "m_flLaggedMovementValue", 1.0);
            }
        }
    }
}

int FindBestReturnBot(int client)
{
    // 1. Exact tracked Bot UserID (prefer alive; never steal if somehow bound to an IDLE human)
    int ownedBot = GetClientOfUserId(g_iOwnedBotUserId[client]);
    if (Mutiny_IsValidClient(ownedBot) && IsFakeClient(ownedBot) && GetClientTeam(ownedBot) == MUTINY_TEAM_SURVIVOR
        && !IsBotOwnedByIdleHuman(ownedBot, client))
    {
        return ownedBot;
    }

    int clientUid = GetClientUserId(client);
    int charMatch = 0;
    int anyAliveBot = 0;
    int anyDeadBot = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || !IsFakeClient(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR)
        {
            continue;
        }
        int botUid = GetClientUserId(i);
        // 2. Bot whose m_humanSpectatorUserID still points directly to this human
        if (GetEntProp(i, Prop_Send, "m_humanSpectatorUserID") == clientUid)
        {
            return i;
        }
        // Never take a bot owned by another mutinied player OR an IDLE human survivor!
        if (IsBotOwnedByAnyone(botUid) || IsBotOwnedByIdleHuman(i, client))
        {
            continue;
        }
        if (IsPlayerAlive(i))
        {
            // 3. Matching original survivor character (alive)
            if (g_bHasSnapshot[client] && charMatch == 0 && GetEntProp(i, Prop_Send, "m_survivorCharacter") == g_iSnapCharacter[client])
            {
                charMatch = i;
            }
            // 4. Any unowned alive survivor bot
            if (anyAliveBot == 0)
            {
                anyAliveBot = i;
            }
        }
        else if (anyDeadBot == 0)
        {
            anyDeadBot = i;
        }
    }

    if (charMatch > 0) return charMatch;
    if (anyAliveBot > 0) return anyAliveBot;
    return anyDeadBot;
}

void RestoreSurvivorIdentity(int client)
{
    if (!g_bHasSnapshot[client] || !Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        return;
    }
    if (g_iSnapCharacter[client] >= 0)
    {
        SetEntProp(client, Prop_Send, "m_survivorCharacter", g_iSnapCharacter[client]);
    }
    if (g_sSnapModel[client][0] != '\0')
    {
        char curModel[128];
        GetClientModel(client, curModel, sizeof(curModel));
        if (!StrEqual(curModel, g_sSnapModel[client], false))
        {
            if (!IsModelPrecached(g_sSnapModel[client]))
            {
                PrecacheModel(g_sSnapModel[client], true);
            }
            SetEntityModel(client, g_sSnapModel[client]);
        }
    }
}

void FinalizeReturn(int client, MutinyReturnReason returnReason)
{
    MutinyReason reason = g_eReason[client];
    int deaths = g_iDeathCount[client];

    RestoreClientGameMode(client);
    ResetReturnedSurvivorMovement(client);

    g_bIsMutinied[client]       = false;
    g_bReturning[client]        = false;
    g_bWasDeadUnrescued[client] = false;
    g_iOwnedBotUserId[client]   = 0;
    g_iTargetBotUserId[client]  = 0;
    g_iKillerUserId[client]     = 0;
    g_iTankOrigMaxHp[client]    = 0;
    g_bHasSnapshot[client]      = false;

    if (returnReason != MutinyReturn_RoundEnd && returnReason != MutinyReturn_SafeRoomAllIn)
    {
        g_fCooldownEnd[client] = GetGameTime() + g_cvGlobalCooldown.FloatValue;
    }

    Call_StartForward(g_fwdOnEnd);
    Call_PushCell(client);
    Call_PushCell(reason);
    Call_PushCell(returnReason);
    Call_PushCell(deaths);
    Call_Finish();

    CheckAndRestoreProtection();
}

public Action Timer_RestoreAITankStats(Handle timer, DataPack dp)
{
    if (!g_bRoundActive)
    {
        return Plugin_Stop;
    }
    dp.Reset();
    int origMaxHp = dp.ReadCell();
    float hpRatio = dp.ReadFloat();
    float targetPos[3];
    targetPos[0] = dp.ReadFloat();
    targetPos[1] = dp.ReadFloat();
    targetPos[2] = dp.ReadFloat();

    int bestTank = 0;
    float bestDist = 400.0;
    float pos[3];

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || !IsFakeClient(i) || GetClientTeam(i) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(i))
        {
            continue;
        }
        if (GetEntProp(i, Prop_Send, "m_zombieClass") != MUTINY_ZC_TANK)
        {
            continue;
        }
        GetClientAbsOrigin(i, pos);
        float d = GetVectorDistance(pos, targetPos);
        if (d < bestDist)
        {
            bestDist = d;
            bestTank = i;
        }
    }

    if (bestTank > 0 && origMaxHp > 0)
    {
        int restoredHp = RoundToCeil(float(origMaxHp) * hpRatio);
        if (restoredHp < 1) restoredHp = 1;
        if (restoredHp > origMaxHp) restoredHp = origMaxHp;
        SetEntProp(bestTank, Prop_Data, "m_iMaxHealth", origMaxHp);
        SetEntityHealth(bestTank, restoredHp);
    }
    return Plugin_Stop;
}

void CleanupAllMutiniedOnRoundEnd(bool isMapTransition)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        if (!g_bIsMutinied[i])
        {
            if (GetClientTeam(i) == MUTINY_TEAM_INFECTED)
            {
                if (isMapTransition)
                {
                    g_bPendingTransitionRecover[i] = true;
                }
                else
                {
                    ChangeClientTeam(i, MUTINY_TEAM_SURVIVOR);
                }
            }
            continue;
        }
        MutinyReason reason = g_eReason[i];
        int deaths = g_iDeathCount[i];

        ClearClientTimers(i);
        CleanupOwnedTankRocks(i);
        RestoreClientGameMode(i);
        g_bIsMutinied[i]       = false;
        g_bReturning[i]        = false;
        g_bWasDeadUnrescued[i] = false;
        g_iOwnedBotUserId[i]   = 0;
        g_iTargetBotUserId[i]  = 0;
        g_iKillerUserId[i]     = 0;
        g_iTankOrigMaxHp[i]    = 0;
        g_bHasSnapshot[i]      = false;

        // Do NOT run ForcePlayerSuicide / Spectator hop / L4D_RespawnPlayer during map_transition!
        // Instead, mark for automatic Survivor recovery as soon as the next chapter loads.
        if (isMapTransition)
        {
            g_bPendingTransitionRecover[i] = true;
        }
        else if (GetClientTeam(i) == MUTINY_TEAM_INFECTED)
        {
            ChangeClientTeam(i, MUTINY_TEAM_SURVIVOR);
        }

        Call_StartForward(g_fwdOnEnd);
        Call_PushCell(i);
        Call_PushCell(reason);
        Call_PushCell(MutinyReturn_RoundEnd);
        Call_PushCell(deaths);
        Call_Finish();
    }
    RestoreServerProtection();
}

public Action Timer_CheckStrandedPlayers(Handle timer)
{
    if (!IsCoreModeActive() || !g_bRoundActive || !L4D_HasMapStarted())
    {
        return Plugin_Stop;
    }
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || g_bIsMutinied[i] || g_bReturning[i])
        {
            continue;
        }
        int team = GetClientTeam(i);
        if (team == MUTINY_TEAM_INFECTED || (g_bPendingTransitionRecover[i] && team != MUTINY_TEAM_SURVIVOR))
        {
            RecoverStrandedClientToSurvivor(i, true);
        }
        else if (team == MUTINY_TEAM_SURVIVOR)
        {
            g_bPendingTransitionRecover[i] = false;
        }
    }
    return Plugin_Stop;
}

public Action Timer_RecoverClientAfterLoad(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client) || !IsCoreModeActive() || g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    int team = GetClientTeam(client);
    if (team == MUTINY_TEAM_INFECTED || (g_bPendingTransitionRecover[client] && team != MUTINY_TEAM_SURVIVOR))
    {
        RecoverStrandedClientToSurvivor(client, true);
    }
    else if (team == MUTINY_TEAM_SURVIVOR)
    {
        g_bPendingTransitionRecover[client] = false;
    }
    return Plugin_Stop;
}

void RecoverStrandedClientToSurvivor(int client, bool notify)
{
    if (!Mutiny_IsValidHuman(client) || g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        g_bPendingTransitionRecover[client] = false;
        g_fStrandedTeam3Since[client] = 0.0;
        return;
    }

    RestoreClientGameMode(client);
    CleanupOwnedTankRocks(client);
    CleanupCustomAbility(client);
    ResetReturnedSurvivorMovement(client);
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);

    if (GetClientTeam(client) == MUTINY_TEAM_INFECTED && IsPlayerAlive(client))
    {
        if (GetEntProp(client, Prop_Send, "m_isGhost") != 1)
        {
            ForcePlayerSuicide(client);
            DataPack dp = new DataPack();
            dp.WriteCell(GetClientUserId(client));
            dp.WriteCell(notify ? 1 : 0);
            RequestFrame(Frame_CompleteStrandedRecover, dp);
            return;
        }
    }

    CompleteStrandedRecover(client, notify);
}

public void Frame_CompleteStrandedRecover(DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    bool notify = (dp.ReadCell() != 0);
    delete dp;

    int client = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(client) && !g_bIsMutinied[client] && !g_bReturning[client])
    {
        CompleteStrandedRecover(client, notify);
    }
}

void CompleteStrandedRecover(int client, bool notify)
{
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        g_bPendingTransitionRecover[client] = false;
        g_fStrandedTeam3Since[client] = 0.0;
        return;
    }

    // 1. Prefer taking over an alive available Survivor Bot
    int bestBot = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && IsFakeClient(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR
            && IsPlayerAlive(i) && !IsBotOwnedByIdleHuman(i, client))
        {
            bestBot = i;
            break;
        }
    }
    // 2. Fallback to any available Survivor Bot
    if (bestBot <= 0)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && IsFakeClient(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR
                && !IsBotOwnedByIdleHuman(i, client))
            {
                bestBot = i;
                break;
            }
        }
    }

    if (bestBot > 0)
    {
        TryTakeOverSurvivorBot(client, bestBot);
    }

    // 3. Direct team switch fallback
    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SURVIVOR);
    }

    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        g_bPendingTransitionRecover[client] = false;
        g_fStrandedTeam3Since[client] = 0.0;
        SetEntProp(client, Prop_Send, "m_iHideHUD", 0);

        // If dead right after map transition before team leaves start area, respawn safely near a teammate
        if (!IsPlayerAlive(client) && !HasTeamLeftStartArea())
        {
            L4D_RespawnPlayer(client);
            for (int i = 1; i <= MaxClients; i++)
            {
                if (i != client && IsClientInGame(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(i))
                {
                    float pos[3];
                    GetClientAbsOrigin(i, pos);
                    TeleportEntity(client, pos, NULL_VECTOR, NULL_VECTOR);
                    break;
                }
            }
        }

        if (notify)
        {
            Mutiny_PrintToChatTag(client, "%t", "Core_AutoRecoveredSurvivor");
        }
        RefreshSurvivorViewModelArms(client);
        CheckAndRestoreProtection();
    }
}

void RecallAllMutinied(MutinyReturnReason reason, bool immediateCleanup)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i])
        {
            continue;
        }
        if (immediateCleanup)
        {
            ClearClientTimers(i);
            CleanupOwnedTankRocks(i);
            RestoreClientGameMode(i);
            ChangeClientTeam(i, MUTINY_TEAM_SURVIVOR);
            g_bIsMutinied[i] = false;
            g_bReturning[i] = false;
        }
        else
        {
            ReturnClientToSurvivor(i, reason);
        }
    }
}

