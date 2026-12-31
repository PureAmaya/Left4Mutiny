// Left4Mutiny Core Submodule: Server All-Bot Protection, Versus Visuals, Ladders & Survivor Glows

// ============================================================================
// Server All-Bot Protection (Silent & Ref-Counted)
// ============================================================================
void EnableServerProtection()
{
    if (g_bProtectionActive)
    {
        return;
    }
    g_bProtectionActive = true;

    if (g_cvSbAllBotGame != null)
    {
        g_iOrigSbAllBotGame = g_cvSbAllBotGame.IntValue;
        SetConVarIntSilent(g_cvSbAllBotGame, 1);
    }
    if (g_cvAllowAllBotTeam != null)
    {
        g_iOrigAllowAllBotTeam = g_cvAllowAllBotTeam.IntValue;
        SetConVarIntSilent(g_cvAllowAllBotTeam, 1);
    }
    if (g_cvDirectorNoHumanZombies != null)
    {
        g_iOrigDirectorNoHumanZombies = g_cvDirectorNoHumanZombies.IntValue;
        SetConVarIntSilent(g_cvDirectorNoHumanZombies, 0);
    }
}

void CheckAndRestoreProtection()
{
    if (GetActiveMutinyCount() <= 0)
    {
        DestroyAllSurvivorGlows();
        RestoreServerProtection();
    }
}

void EnsureTeam3SlotHeadroom(int extraSlots)
{
    if (g_cvZMaxPlayerZombies == null)
    {
        return;
    }
    int needed = GetTeamClientCount(MUTINY_TEAM_INFECTED) + extraSlots;
    if (g_cvZMaxPlayerZombies.IntValue < needed)
    {
        if (!g_bZMaxZombiesBumped)
        {
            g_iOrigZMaxPlayerZombies = g_cvZMaxPlayerZombies.IntValue;
            g_bZMaxZombiesBumped = true;
        }
        SetConVarIntSilent(g_cvZMaxPlayerZombies, needed);
    }
}

void RestoreZMaxPlayerZombiesIfSafe()
{
    if (!g_bZMaxZombiesBumped || g_cvZMaxPlayerZombies == null)
    {
        return;
    }
    if (GetTeamClientCount(MUTINY_TEAM_INFECTED) <= g_iOrigZMaxPlayerZombies)
    {
        g_bZMaxZombiesBumped = false;
        SetConVarIntSilent(g_cvZMaxPlayerZombies, g_iOrigZMaxPlayerZombies);
    }
}

void RestoreServerProtection()
{
    if (g_bZMaxZombiesBumped && g_cvZMaxPlayerZombies != null)
    {
        g_bZMaxZombiesBumped = false;
        SetConVarIntSilent(g_cvZMaxPlayerZombies, g_iOrigZMaxPlayerZombies);
    }

    if (!g_bProtectionActive)
    {
        return;
    }
    g_bProtectionActive = false;

    if (g_cvSbAllBotGame != null)
    {
        SetConVarIntSilent(g_cvSbAllBotGame, g_iOrigSbAllBotGame);
    }
    if (g_cvAllowAllBotTeam != null)
    {
        SetConVarIntSilent(g_cvAllowAllBotTeam, g_iOrigAllowAllBotTeam);
    }
    if (g_cvDirectorNoHumanZombies != null)
    {
        SetConVarIntSilent(g_cvDirectorNoHumanZombies, g_iOrigDirectorNoHumanZombies);
    }
}

void SetConVarIntSilent(ConVar cv, int value)
{
    int flags = cv.Flags;
    cv.Flags = (flags & ~FCVAR_NOTIFY);
    cv.IntValue = value;
    cv.Flags = flags;
}

// ============================================================================
// Infected Versus Visuals & Climbable Ladder Guide Beams (Coop / Realism)
// ============================================================================
void ApplyClientVersusModeVisuals(int client)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return;
    }
    if (g_cvInfectedVersusHud.BoolValue && g_cvMpGameMode != null)
    {
        SendConVarValue(client, g_cvMpGameMode, "versus");
        g_bSpoofedVersusMode[client] = true;
    }
    if (g_cvSurvivorGlow.BoolValue)
    {
        if (g_cvSvDisableGlowSurvivors != null)
        {
            SendConVarValue(client, g_cvSvDisableGlowSurvivors, "0");
        }
        UpdateAllSurvivorGlows();
    }
}

void RestoreClientGameMode(int client)
{
    if (Mutiny_IsValidHuman(client) && g_cvSvDisableGlowSurvivors != null)
    {
        char origGlow[16];
        g_cvSvDisableGlowSurvivors.GetString(origGlow, sizeof(origGlow));
        if (origGlow[0] != '\0')
        {
            SendConVarValue(client, g_cvSvDisableGlowSurvivors, origGlow);
        }
    }
    if (!g_bSpoofedVersusMode[client])
    {
        return;
    }
    g_bSpoofedVersusMode[client] = false;
    if (g_cvMpGameMode != null && Mutiny_IsValidHuman(client))
    {
        char origMode[32];
        g_cvMpGameMode.GetString(origMode, sizeof(origMode));
        if (origMode[0] == '\0')
        {
            strcopy(origMode, sizeof(origMode), "coop");
        }
        SendConVarValue(client, g_cvMpGameMode, origMode);
    }
}

// ============================================================================
// Per-Team Through-Wall Survivor Highlight Glows (prop_dynamic_ornament + SetTransmit)
// ============================================================================
int ComputeSurvivorGlowColor(int survivor)
{
    int r, g, b;
    if (L4D_IsPlayerIncapacitated(survivor) || IsPlayerPinnedOrHanging(survivor))
    {
        r = 255; g = 45; b = 45;
    }
    else
    {
        int totalHp = GetClientHealth(survivor) + L4D_GetPlayerTempHealth(survivor);
        bool isBW = (GetEntProp(survivor, Prop_Send, "m_bIsOnThirdStrike") == 1);
        if (isBW || totalHp < 25)
        {
            r = 255; g = 60; b = 40;
        }
        else if (totalHp < 40)
        {
            r = 255; g = 200; b = 30;
        }
        else
        {
            r = 60; g = 255; b = 60;
        }
    }
    return (r | (g << 8) | (b << 16));
}

void CreateSurvivorGlowFor(int survivor)
{
    DestroySurvivorGlowFor(survivor);

    if (!IsClientInGame(survivor) || GetClientTeam(survivor) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(survivor))
    {
        return;
    }

    char model[128];
    GetClientModel(survivor, model, sizeof(model));
    if (model[0] == '\0')
    {
        return;
    }

    int glow = CreateEntityByName("prop_dynamic_ornament");
    if (glow == -1)
    {
        return;
    }

    DispatchKeyValue(glow, "targetname", "l4d2_mutiny_surv_glow");
    DispatchKeyValue(glow, "model", model);
    DispatchKeyValue(glow, "solid", "0");
    DispatchKeyValue(glow, "disableshadows", "1");
    DispatchSpawn(glow);

    int color = ComputeSurvivorGlowColor(survivor);
    SetEntProp(glow, Prop_Send, "m_CollisionGroup", 0);
    SetEntProp(glow, Prop_Send, "m_nSolidType", 0);
    SetEntProp(glow, Prop_Send, "m_iGlowType", 3);
    SetEntProp(glow, Prop_Send, "m_nGlowRange", 0);
    SetEntProp(glow, Prop_Send, "m_nGlowRangeMin", 0);
    SetEntProp(glow, Prop_Send, "m_glowColorOverride", color);
    AcceptEntityInput(glow, "StartGlowing");

    // Hide the duplicated mesh so ONLY the glowing silhouette renders
    SetEntityRenderMode(glow, RENDER_TRANSCOLOR);
    SetEntityRenderColor(glow, 0, 0, 0, 0);

    // Bone-merge attach to survivor so animations & crouching stay perfectly synced
    SetVariantString("!activator");
    AcceptEntityInput(glow, "SetParent", survivor);
    SetVariantString("!activator");
    AcceptEntityInput(glow, "SetAttached", survivor);

    // Use FL_EDICT_FULLCHECK so SDKHook_SetTransmit always runs (even outside PVS) and never leaks glow to Survivors
    ClearGlowEdictTransmitFlags(glow);
    SDKHook(glow, SDKHook_SetTransmit, Hook_SurvivorGlowTransmit);

    g_iSurvGlowEntRef[survivor] = EntIndexToEntRef(glow);
    g_iSurvGlowColor[survivor] = color;
    strcopy(g_sSurvGlowModel[survivor], sizeof(g_sSurvGlowModel[]), model);
}

void ClearGlowEdictTransmitFlags(int ent)
{
    int flags = GetEdictFlags(ent);
    if (flags & (FL_EDICT_ALWAYS | FL_EDICT_DONTSEND | FL_EDICT_PVSCHECK))
    {
        SetEdictFlags(ent, flags & ~(FL_EDICT_ALWAYS | FL_EDICT_DONTSEND | FL_EDICT_PVSCHECK));
    }
}

bool HasActiveTeam3MutinyHuman()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (Mutiny_IsValidHuman(i) && g_bIsMutinied[i] && !g_bReturning[i] && GetClientTeam(i) == MUTINY_TEAM_INFECTED)
        {
            return true;
        }
    }
    return false;
}

void RemoveGlowEntityCleanly(int ent)
{
    if (ent <= MaxClients || !IsValidEntity(ent))
    {
        return;
    }
    SDKUnhook(ent, SDKHook_SetTransmit, Hook_SurvivorGlowTransmit);
    SetEntProp(ent, Prop_Send, "m_iGlowType", 0);
    SetEntProp(ent, Prop_Send, "m_glowColorOverride", 0);
    AcceptEntityInput(ent, "StopGlowing");
    AcceptEntityInput(ent, "Detach");
    AcceptEntityInput(ent, "ClearParent");
    RemoveEntity(ent);
}

void DestroySurvivorGlowFor(int survivor)
{
    if (survivor <= 0 || survivor > MaxClients)
    {
        return;
    }
    if (g_iSurvGlowEntRef[survivor] != 0 && g_iSurvGlowEntRef[survivor] != INVALID_ENT_REFERENCE)
    {
        int ent = EntRefToEntIndex(g_iSurvGlowEntRef[survivor]);
        if (ent > MaxClients && IsValidEntity(ent))
        {
            RemoveGlowEntityCleanly(ent);
        }
    }
    g_iSurvGlowEntRef[survivor] = INVALID_ENT_REFERENCE;
    g_iSurvGlowColor[survivor] = 0;
    g_sSurvGlowModel[survivor][0] = '\0';
}

void DestroyAllSurvivorGlows()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_iSurvGlowEntRef[i] != INVALID_ENT_REFERENCE && g_iSurvGlowEntRef[i] != 0)
        {
            DestroySurvivorGlowFor(i);
        }
    }

    // Sweep any orphaned ornament entities created by this plugin
    int ent = -1;
    char targetname[32];
    while ((ent = FindEntityByClassname(ent, "prop_dynamic_ornament")) != -1)
    {
        if (!IsValidEntity(ent)) continue;
        GetEntPropString(ent, Prop_Data, "m_iName", targetname, sizeof(targetname));
        if (StrEqual(targetname, "l4d2_mutiny_surv_glow"))
        {
            RemoveGlowEntityCleanly(ent);
        }
    }
}

void UpdateAllSurvivorGlows()
{
    if (!HasActiveTeam3MutinyHuman())
    {
        DestroyAllSurvivorGlows();
        return;
    }

    char model[128];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            if (g_iSurvGlowEntRef[i] != INVALID_ENT_REFERENCE && g_iSurvGlowEntRef[i] != 0)
            {
                DestroySurvivorGlowFor(i);
            }
            continue;
        }

        int ent = (g_iSurvGlowEntRef[i] != 0 && g_iSurvGlowEntRef[i] != INVALID_ENT_REFERENCE)
            ? EntRefToEntIndex(g_iSurvGlowEntRef[i]) : INVALID_ENT_REFERENCE;
        GetClientModel(i, model, sizeof(model));
        if (ent <= MaxClients || !IsValidEntity(ent) || GetEntPropEnt(ent, Prop_Data, "m_hMoveParent") != i || !StrEqual(model, g_sSurvGlowModel[i], false))
        {
            CreateSurvivorGlowFor(i);
            continue;
        }

        int newColor = ComputeSurvivorGlowColor(i);
        if (newColor != g_iSurvGlowColor[i])
        {
            SetEntProp(ent, Prop_Send, "m_glowColorOverride", newColor);
            g_iSurvGlowColor[i] = newColor;
        }
        ClearGlowEdictTransmitFlags(ent);
    }
}

public Action Hook_SurvivorGlowTransmit(int entity, int client)
{
    ClearGlowEdictTransmitFlags(entity);
    if (client > 0 && client <= MaxClients && g_bIsMutinied[client] && !g_bReturning[client] && GetClientTeam(client) == MUTINY_TEAM_INFECTED)
    {
        return Plugin_Continue;
    }
    return Plugin_Handled;
}

void RestoreAllClientsGameMode()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_bSpoofedVersusMode[i])
        {
            RestoreClientGameMode(i);
        }
    }
}

public Action Timer_CacheMapLadders(Handle timer)
{
    CacheMapLadders();
    return Plugin_Stop;
}

void CacheMapLadders()
{
    g_iCachedLadderCount = 0;

    int ent = -1;
    float origin[3], mins[3], maxs[3], normal[3];
    while ((ent = FindEntityByClassname(ent, "func_simpleladder")) != -1)
    {
        if (g_iCachedLadderCount >= MAX_CACHED_LADDERS)
        {
            break;
        }
        if (!HasEntProp(ent, Prop_Send, "m_vecMins") || !HasEntProp(ent, Prop_Send, "m_vecMaxs"))
        {
            continue;
        }

        origin[0] = origin[1] = origin[2] = 0.0;
        if (HasEntProp(ent, Prop_Send, "m_vecOrigin"))
        {
            GetEntPropVector(ent, Prop_Send, "m_vecOrigin", origin);
        }
        GetEntPropVector(ent, Prop_Send, "m_vecMins", mins);
        GetEntPropVector(ent, Prop_Send, "m_vecMaxs", maxs);

        float worldMin[3], worldMax[3];
        worldMin[0] = origin[0] + mins[0];
        worldMin[1] = origin[1] + mins[1];
        worldMin[2] = origin[2] + mins[2];
        worldMax[0] = origin[0] + maxs[0];
        worldMax[1] = origin[1] + maxs[1];
        worldMax[2] = origin[2] + maxs[2];

        // Skip degenerate tiny brushes
        if ((worldMax[2] - worldMin[2]) < 24.0)
        {
            continue;
        }

        normal[0] = normal[1] = normal[2] = 0.0;
        if (HasEntProp(ent, Prop_Send, "m_climbableNormal"))
        {
            GetEntPropVector(ent, Prop_Send, "m_climbableNormal", normal);
        }

        float center[3];
        center[0] = (worldMin[0] + worldMax[0]) * 0.5;
        center[1] = (worldMin[1] + worldMax[1]) * 0.5;
        center[2] = (worldMin[2] + worldMax[2]) * 0.5;

        // Compute horizontal tangent along ladder face for left/right rail beams
        float tang[3];
        float normLenXY = SquareRoot(normal[0] * normal[0] + normal[1] * normal[1]);
        if (normLenXY > 0.01)
        {
            normal[0] /= normLenXY;
            normal[1] /= normLenXY;
            tang[0] = -normal[1];
            tang[1] =  normal[0];
            tang[2] =  0.0;
        }
        else
        {
            normal[0] = normal[1] = 0.0;
            if ((worldMax[0] - worldMin[0]) >= (worldMax[1] - worldMin[1]))
            {
                tang[0] = 1.0;
                tang[1] = 0.0;
            }
            else
            {
                tang[0] = 0.0;
                tang[1] = 1.0;
            }
            tang[2] = 0.0;
        }

        // Push beams slightly outward from wall along normal to avoid z-fighting
        float faceX = center[0] + normal[0] * 4.0;
        float faceY = center[1] + normal[1] * 4.0;
        float width = FloatAbs(tang[0]) * (worldMax[0] - worldMin[0]) + FloatAbs(tang[1]) * (worldMax[1] - worldMin[1]);
        float halfW = width * 0.42;
        if (halfW < 10.0) halfW = 10.0;
        if (halfW > 22.0) halfW = 22.0;

        int teamNum = HasEntProp(ent, Prop_Send, "m_iTeamNum") ? GetEntProp(ent, Prop_Send, "m_iTeamNum") : 0;
        // Skip survivor-only ladders (team 1) if any custom map tags them
        if (teamNum == 1)
        {
            continue;
        }

        int idx = g_iCachedLadderCount++;
        g_iLadderEntRef[idx] = EntIndexToEntRef(ent);
        g_iLadderTeam[idx] = teamNum;

        g_vLadderCenter[idx][0] = faceX;
        g_vLadderCenter[idx][1] = faceY;
        g_vLadderCenter[idx][2] = center[2];

        g_vLadderLeftBot[idx][0]  = faceX - tang[0] * halfW;
        g_vLadderLeftBot[idx][1]  = faceY - tang[1] * halfW;
        g_vLadderLeftBot[idx][2]  = worldMin[2];

        g_vLadderLeftTop[idx][0]  = g_vLadderLeftBot[idx][0];
        g_vLadderLeftTop[idx][1]  = g_vLadderLeftBot[idx][1];
        g_vLadderLeftTop[idx][2]  = worldMax[2];

        g_vLadderRightBot[idx][0] = faceX + tang[0] * halfW;
        g_vLadderRightBot[idx][1] = faceY + tang[1] * halfW;
        g_vLadderRightBot[idx][2] = worldMin[2];

        g_vLadderRightTop[idx][0] = g_vLadderRightBot[idx][0];
        g_vLadderRightTop[idx][1] = g_vLadderRightBot[idx][1];
        g_vLadderRightTop[idx][2] = worldMax[2];
    }
}

void DrawNearbyLaddersForClient(int client)
{
    float clientPos[3];
    GetClientAbsOrigin(client, clientPos);

    // Pick up to 10 closest climbable ladders within 1200 units (max 20 beams per client)
    int bestIdx[10];
    float bestDist[10];
    int found = 0;

    for (int i = 0; i < g_iCachedLadderCount; i++)
    {
        if (EntRefToEntIndex(g_iLadderEntRef[i]) == INVALID_ENT_REFERENCE)
        {
            continue;
        }
        float d = GetVectorDistance(clientPos, g_vLadderCenter[i]);
        if (d > 1200.0)
        {
            continue;
        }

        if (found < 10)
        {
            bestIdx[found] = i;
            bestDist[found] = d;
            found++;
        }
        else
        {
            int worstSlot = 0;
            for (int k = 1; k < 10; k++)
            {
                if (bestDist[k] > bestDist[worstSlot])
                {
                    worstSlot = k;
                }
            }
            if (d < bestDist[worstSlot])
            {
                bestIdx[worstSlot] = i;
                bestDist[worstSlot] = d;
            }
        }
    }

    int infectedColor[4] = {255, 110, 35, 210};
    int sharedColor[4]   = {140, 225, 255, 175};

    for (int k = 0; k < found; k++)
    {
        int idx = bestIdx[k];
        int color[4];
        if (g_iLadderTeam[idx] == 2)
        {
            color = infectedColor;
        }
        else
        {
            color = sharedColor;
        }

        TE_SetupBeamPoints(g_vLadderLeftBot[idx], g_vLadderLeftTop[idx], g_iBeamSprite, 0, 0, 0, 1.05, 2.5, 2.5, 0, 0.0, color, 0);
        TE_SendToClient(client);

        TE_SetupBeamPoints(g_vLadderRightBot[idx], g_vLadderRightTop[idx], g_iBeamSprite, 0, 0, 0, 1.05, 2.5, 2.5, 0, 0.0, color, 0);
        TE_SendToClient(client);
    }
}

