// Left4Mutiny Core Submodule: LOS Validation, NavMesh Spawn, Ghost Controls & Far-Warp

int CheckGhostSpawnVisibility(int client, char[] reason, int maxlen)
{
    float ghostOrigin[3];
    GetClientAbsOrigin(client, ghostOrigin);

    bool ducking = ((GetEntityFlags(client) & FL_DUCKING) != 0);
    float ghostCenter[3];
    ghostCenter[0] = ghostOrigin[0];
    ghostCenter[1] = ghostOrigin[1];
    ghostCenter[2] = ghostOrigin[2] + (ducking ? 26.0 : 36.0);

    float samplePts[3][3];
    samplePts[0][0] = ghostOrigin[0];
    samplePts[0][1] = ghostOrigin[1];
    samplePts[0][2] = ghostOrigin[2] + 16.0;

    samplePts[1][0] = ghostOrigin[0];
    samplePts[1][1] = ghostOrigin[1];
    samplePts[1][2] = ghostOrigin[2] + (ducking ? 28.0 : 38.0);

    samplePts[2][0] = ghostOrigin[0];
    samplePts[2][1] = ghostOrigin[1];
    samplePts[2][2] = ghostOrigin[2] + (ducking ? 44.0 : 60.0);

    float minDist = g_cvGhostMinDist.FloatValue;
    float survEye[3], survAng[3], survFwd[3], toGhost[3];

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }

        GetClientEyePosition(i, survEye);
        float dist = GetVectorDistance(survEye, ghostCenter);

        if (minDist > 0.0 && dist < minDist)
        {
            FormatEx(reason, maxlen, "%T", "Core_GhostTooClose", client);
            return 1;
        }

        // Check if ghost is within survivor's field of view
        GetClientEyeAngles(i, survAng);
        GetAngleVectors(survAng, survFwd, NULL_VECTOR, NULL_VECTOR);
        MakeVectorFromPoints(survEye, ghostCenter, toGhost);
        NormalizeVector(toGhost, toGhost);

        float dot = GetVectorDotProduct(survFwd, toGhost);
        // Cover 16:9 widescreen FOV (~60 deg half-angle at distance, ~70 deg up close)
        float cosThreshold = (dist < 350.0) ? 0.35 : 0.50;
        if (dot <= cosThreshold)
        {
            continue;
        }

        // Ray-trace from survivor's eye to ghost's lower/mid/upper body (ignoring players)
        for (int p = 0; p < 3; p++)
        {
            Handle tr = TR_TraceRayFilterEx(survEye, samplePts[p], MASK_VISIBLE, RayType_EndPoint, TraceFilter_IgnorePlayers, client);
            bool blocked = (TR_DidHit(tr) && TR_GetFraction(tr) < 0.98);
            delete tr;

            if (!blocked)
            {
                FormatEx(reason, maxlen, "%T", "Core_GhostInSight", client);
                return 2;
            }
        }
    }

    return 0;
}

bool IsPositionVisibleToAnySurvivor(const float pos[3], float minDist)
{
    float center[3];
    center[0] = pos[0];
    center[1] = pos[1];
    center[2] = pos[2] + 38.0;

    float head[3];
    head[0] = pos[0];
    head[1] = pos[1];
    head[2] = pos[2] + 60.0;

    float survEye[3], survAng[3], survFwd[3], toPos[3];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        GetClientEyePosition(i, survEye);
        float dist = GetVectorDistance(survEye, center);
        if (minDist > 0.0 && dist < minDist)
        {
            return true;
        }

        GetClientEyeAngles(i, survAng);
        GetAngleVectors(survAng, survFwd, NULL_VECTOR, NULL_VECTOR);
        MakeVectorFromPoints(survEye, center, toPos);
        NormalizeVector(toPos, toPos);

        float dot = GetVectorDotProduct(survFwd, toPos);
        float cosThreshold = (dist < 350.0) ? 0.35 : 0.50;
        if (dot <= cosThreshold)
        {
            continue;
        }

        Handle tr = TR_TraceRayFilterEx(survEye, center, MASK_VISIBLE, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
        bool blockedCenter = (TR_DidHit(tr) && TR_GetFraction(tr) < 0.98);
        delete tr;
        if (!blockedCenter)
        {
            return true;
        }

        tr = TR_TraceRayFilterEx(survEye, head, MASK_VISIBLE, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
        bool blockedHead = (TR_DidHit(tr) && TR_GetFraction(tr) < 0.98);
        delete tr;
        if (!blockedHead)
        {
            return true;
        }
    }
    return false;
}

void GetInfectedHullBounds(int zc, float mins[3], float maxs[3])
{
    if (zc == MUTINY_ZC_TANK)
    {
        mins[0] = -20.0; mins[1] = -20.0; mins[2] = 0.0;
        maxs[0] =  20.0; maxs[1] =  20.0; maxs[2] = 82.0;
    }
    else
    {
        mins[0] = -16.0; mins[1] = -16.0; mins[2] = 0.0;
        maxs[0] =  16.0; maxs[1] =  16.0; maxs[2] = 72.0;
    }
}

/**
 * Check if a live/ghost infected player is stuck inside solid geometry, outside the world,
 * off-NavMesh, or has no walkable NavMesh path to any alive survivor.
 */
bool IsClientStuckOrUnreachable(int client, float maxPathLen = 2800.0)
{
    if (!Mutiny_IsValidClient(client) || !IsPlayerAlive(client))
    {
        return false;
    }

    float pos[3];
    GetClientAbsOrigin(client, pos);
    if (TR_PointOutsideWorld(pos))
    {
        return true;
    }

    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    float mins[3], maxs[3];
    GetInfectedHullBounds(zc, mins, maxs);

    Handle hullTr = TR_TraceHullFilterEx(pos, pos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnorePlayers, client);
    bool stuck = (TR_DidHit(hullTr) || TR_StartSolid(hullTr) || TR_AllSolid(hullTr));
    delete hullTr;
    if (stuck)
    {
        return true;
    }

    if (g_bHasNativeNearestNav)
    {
        Address myNav = L4D_GetNearestNavArea(pos, 150.0, false, false, true, MUTINY_TEAM_INFECTED);
        if (myNav == Address_Null)
        {
            return true;
        }
        if (g_bHasNativeNavBlocked && L4D_NavArea_IsBlocked(myNav, MUTINY_TEAM_INFECTED, false))
        {
            return true;
        }

        if (g_bHasNativeBuildPath)
        {
            int nearestSurv = 0;
            GetNearestAliveSurvivorDistance(client, nearestSurv);
            if (nearestSurv > 0)
            {
                float survPos[3];
                GetClientAbsOrigin(nearestSurv, survPos);
                Address survNav = L4D_GetNearestNavArea(survPos, 200.0, false, false, true, MUTINY_TEAM_SURVIVOR);
                if (survNav != Address_Null)
                {
                    if (!L4D2_NavAreaBuildPath(myNav, survNav, maxPathLen, MUTINY_TEAM_INFECTED, false))
                    {
                        return true;
                    }
                }
            }
        }
    }

    return false;
}

/**
 * Validate a candidate infected spawn position:
 * 1. Inside world bounds & standing hull completely unobstructed (never inside a wall/prop/ceiling)
 * 2. Solid floor underneath (snapped cleanly to ground)
 * 3. On a valid, unblocked NavArea with a real walkable NavMesh path to refSurvivor
 * 4. Optionally hidden from all alive survivors' line of sight and outside minDist
 */
bool IsValidInfectedSpawnSpot(const float candidatePos[3], int zc, int refSurvivor, float outPos[3], bool requireHidden)
{
    float mins[3], maxs[3];
    GetInfectedHullBounds(zc, mins, maxs);

    // Snap down to solid floor from slightly above candidatePos
    float traceStart[3], traceEnd[3];
    traceStart[0] = candidatePos[0];
    traceStart[1] = candidatePos[1];
    traceStart[2] = candidatePos[2] + 24.0;

    traceEnd[0] = candidatePos[0];
    traceEnd[1] = candidatePos[1];
    traceEnd[2] = candidatePos[2] - 72.0;

    Handle groundTr = TR_TraceRayFilterEx(traceStart, traceEnd, MASK_PLAYERSOLID, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
    bool hitGround = TR_DidHit(groundTr);
    bool startSolid = TR_StartSolid(groundTr);
    float groundPos[3];
    if (hitGround)
    {
        TR_GetEndPosition(groundPos, groundTr);
    }
    delete groundTr;

    if (!hitGround || startSolid)
    {
        return false;
    }

    // Try slight vertical clearances above groundPos (handles uneven terrain/ramps)
    bool hullClear = false;
    float checkPos[3];
    static const float zNudges[3] = {4.0, 12.0, 20.0};
    for (int n = 0; n < 3; n++)
    {
        checkPos[0] = groundPos[0];
        checkPos[1] = groundPos[1];
        checkPos[2] = groundPos[2] + zNudges[n];

        if (TR_PointOutsideWorld(checkPos))
        {
            continue;
        }

        Handle hullTr = TR_TraceHullFilterEx(checkPos, checkPos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnorePlayers, 0);
        bool blocked = (TR_DidHit(hullTr) || TR_StartSolid(hullTr) || TR_AllSolid(hullTr));
        delete hullTr;
        if (!blocked)
        {
            hullClear = true;
            break;
        }
    }

    if (!hullClear)
    {
        return false;
    }

    // Must sit on a valid, unblocked Infected NavArea & have a walkable path to refSurvivor
    Address spawnNav = Address_Null;
    if (g_bHasNativeNearestNav)
    {
        spawnNav = L4D_GetNearestNavArea(checkPos, 150.0, false, false, true, MUTINY_TEAM_INFECTED);
        if (spawnNav == Address_Null)
        {
            return false;
        }
        if (g_bHasNativeNavBlocked && L4D_NavArea_IsBlocked(spawnNav, MUTINY_TEAM_INFECTED, false))
        {
            return false;
        }

        if (g_bHasNativeBuildPath && refSurvivor > 0 && IsClientInGame(refSurvivor) && IsPlayerAlive(refSurvivor))
        {
            float survPos[3];
            GetClientAbsOrigin(refSurvivor, survPos);
            Address survNav = L4D_GetNearestNavArea(survPos, 200.0, false, false, true, MUTINY_TEAM_SURVIVOR);
            if (survNav != Address_Null)
            {
                if (!L4D2_NavAreaBuildPath(spawnNav, survNav, 2500.0, MUTINY_TEAM_INFECTED, false))
                {
                    return false;
                }
            }
        }
    }

    if (requireHidden)
    {
        float minDist = g_cvGhostMinDist.FloatValue;
        if (minDist < 220.0) minDist = 220.0;
        if (zc == MUTINY_ZC_TANK && minDist < 320.0) minDist = 320.0;

        bool skipRayCheck = false;
        if (spawnNav != Address_Null)
        {
            // Left 4 DHooks v1.167+: O(1) engine NavArea visibility pre-check
            if (g_bHasNativeNavCompVis && L4D_IsCompletelyVisibleToTeam(view_as<int>(spawnNav), MUTINY_TEAM_SURVIVOR))
            {
                return false;
            }
            if (g_bHasNativeNavPotVis && !L4D_IsPotentiallyVisibleToTeam(view_as<int>(spawnNav), MUTINY_TEAM_SURVIVOR))
            {
                // PVS guarantees no survivor can see this NavArea; only enforce minimum distance
                if (IsPositionTooCloseToAnySurvivor(checkPos, minDist))
                {
                    return false;
                }
                skipRayCheck = true;
            }
        }

        if (!skipRayCheck && IsPositionVisibleToAnySurvivor(checkPos, minDist))
        {
            return false;
        }
    }

    outPos = checkPos;
    return true;
}

bool IsPositionTooCloseToAnySurvivor(const float pos[3], float minDist)
{
    if (minDist <= 0.0) return false;
    float survPos[3];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, survPos);
        if (GetVectorDistance(survPos, pos) < minDist)
        {
            return true;
        }
    }
    return false;
}

/**
 * Find a valid, hull-clear, NavMesh-reachable spawn spot near refSurvivor.
 * Tier 1: Validated Vanilla NavMesh L4D_GetRandomPZSpawnPosition (verified not in wall & reachable).
 * Tier 2: Validated Geometry + NavMesh reachable fallback for custom/third-party maps.
 * Tier 3: Optional visible-but-reachable fallback (used for Ghosts/stuck Tanks so they never stay in walls).
 */
bool FindGhostSpawnNearSurvivor(int refSurvivor, int zc, float outPos[3], bool allowVisibleFallback = false)
{
    if (refSurvivor <= 0 || !IsClientInGame(refSurvivor) || !IsPlayerAlive(refSurvivor))
    {
        refSurvivor = FindRandomAliveSurvivor();
        if (refSurvivor <= 0)
        {
            return false;
        }
    }

    // Tier 1: Try engine PZ spawn up to 8 times, strictly validating hull & NavMesh path!
    float candidate[3];
    for (int t = 0; t < 8; t++)
    {
        if (L4D_GetRandomPZSpawnPosition(refSurvivor, zc, 15, candidate))
        {
            if (IsValidInfectedSpawnSpot(candidate, zc, refSurvivor, outPos, true))
            {
                return true;
            }
        }
    }

    float survPos[3], survAng[3];
    GetClientAbsOrigin(refSurvivor, survPos);
    GetClientEyeAngles(refSurvivor, survAng);

    // Tier 2: Sample 24 candidate offsets around survivor (hidden + hull-clear + NavMesh reachable)
    float baseYaw = survAng[1] + 180.0;
    for (int attempt = 0; attempt < 24; attempt++)
    {
        float yawDeg = baseYaw + float(attempt) * 15.0 + GetRandomFloat(-7.0, 7.0);
        float yawRad = DegToRad(yawDeg);
        float radius = GetRandomFloat(280.0, 900.0);

        float traceStart[3], traceEnd[3];
        traceStart[0] = survPos[0] + Cosine(yawRad) * radius;
        traceStart[1] = survPos[1] + Sine(yawRad) * radius;
        traceStart[2] = survPos[2] + 160.0;

        traceEnd[0] = traceStart[0];
        traceEnd[1] = traceStart[1];
        traceEnd[2] = survPos[2] - 260.0;

        Handle tr = TR_TraceRayFilterEx(traceStart, traceEnd, MASK_PLAYERSOLID, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
        bool hitGround = (TR_DidHit(tr) && !TR_StartSolid(tr));
        float groundPos[3];
        if (hitGround)
        {
            TR_GetEndPosition(groundPos, tr);
        }
        delete tr;

        if (!hitGround)
        {
            continue;
        }

        if (IsValidInfectedSpawnSpot(groundPos, zc, refSurvivor, outPos, true))
        {
            return true;
        }
    }

    // Tier 3: Reachable fallback without strict LOS check (prevents spawning inside walls on cramped custom maps)
    if (allowVisibleFallback)
    {
        for (int attempt = 0; attempt < 16; attempt++)
        {
            float yawDeg = baseYaw + float(attempt) * 22.5;
            float yawRad = DegToRad(yawDeg);
            float radius = GetRandomFloat(180.0, 560.0);

            float traceStart[3], traceEnd[3];
            traceStart[0] = survPos[0] + Cosine(yawRad) * radius;
            traceStart[1] = survPos[1] + Sine(yawRad) * radius;
            traceStart[2] = survPos[2] + 120.0;

            traceEnd[0] = traceStart[0];
            traceEnd[1] = traceStart[1];
            traceEnd[2] = survPos[2] - 220.0;

            Handle tr = TR_TraceRayFilterEx(traceStart, traceEnd, MASK_PLAYERSOLID, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
            bool hitGround = (TR_DidHit(tr) && !TR_StartSolid(tr));
            float groundPos[3];
            if (hitGround)
            {
                TR_GetEndPosition(groundPos, tr);
            }
            delete tr;

            if (hitGround && IsValidInfectedSpawnSpot(groundPos, zc, refSurvivor, outPos, false))
            {
                return true;
            }
        }

        // Last-resort: refSurvivor's own position (guaranteed playable & reachable!)
        if (IsValidInfectedSpawnSpot(survPos, zc, refSurvivor, outPos, false))
        {
            return true;
        }
    }

    return false;
}

void CleanupCustomAbility(int client)
{
    int ability = GetEntPropEnt(client, Prop_Send, "m_customAbility");
    if (ability > MaxClients && IsValidEntity(ability))
    {
        RemoveEntity(ability);
        SetEntPropEnt(client, Prop_Send, "m_customAbility", -1);
    }
}

void SafeSetInfectedClass(int client, int zc)
{
    if (!Mutiny_IsValidClient(client) || GetClientTeam(client) != MUTINY_TEAM_INFECTED)
    {
        return;
    }
    if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
    {
        return;
    }
    CleanupCustomAbility(client);
    L4D_SetClass(client, zc);
}

int FindRandomAliveSurvivor()
{
    int survs[MAXPLAYERS + 1];
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(i))
        {
            survs[count++] = i;
        }
    }
    if (count <= 0)
    {
        return 0;
    }
    return survs[GetRandomInt(0, count - 1)];
}

bool IsGhostPositionClear(int client, float outPos[3])
{
    GetClientAbsOrigin(client, outPos);

    float mins[3] = {-16.0, -16.0, 0.0};
    float maxs[3] = { 16.0,  16.0, 72.0};
    if (GetEntityFlags(client) & FL_DUCKING)
    {
        maxs[2] = 52.0;
    }

    Handle tr = TR_TraceHullFilterEx(outPos, outPos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnoreSelf, client);
    bool hit = TR_DidHit(tr);
    delete tr;
    if (!hit)
    {
        return true;
    }

    // Try nudging up slightly (e.g., uneven stairs or slope)
    float tryPos[3];
    tryPos = outPos;
    tryPos[2] += 10.0;
    tr = TR_TraceHullFilterEx(tryPos, tryPos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnoreSelf, client);
    hit = TR_DidHit(tr);
    delete tr;
    if (!hit)
    {
        outPos = tryPos;
        return true;
    }

    return false;
}

public bool TraceFilter_IgnoreSelf(int entity, int contentsMask, any data)
{
    return (entity != data);
}

public void Frame_GhostTryMaterialize(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client))
    {
        return;
    }
    if (GetEntProp(client, Prop_Send, "m_isGhost") != 1)
    {
        return;
    }

    float clearPos[3];
    if (!IsGhostPositionClear(client, clearPos))
    {
        Mutiny_PrintHintText(client, "%t", "Core_GhostNoRoom");
        return;
    }

    if (g_cvGhostLosCheck.BoolValue)
    {
        char blockMsg[128];
        if (CheckGhostSpawnVisibility(client, blockMsg, sizeof(blockMsg)) != 0)
        {
            PrintHintText(client, "%s", blockMsg);
            return;
        }
    }

    float curPos[3];
    GetClientAbsOrigin(client, curPos);
    if (FloatAbs(clearPos[2] - curPos[2]) > 0.5)
    {
        TeleportEntity(client, clearPos, NULL_VECTOR, NULL_VECTOR);
    }

    // Clear Coop's ghost spawn block bits and materialize cleanly via left4dhooks
    SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);
    g_bAllowPluginMaterialize[client] = true;
    int ability = L4D_MaterializeFromGhost(client);
    g_bAllowPluginMaterialize[client] = false;

    if (ability != -1 || GetEntProp(client, Prop_Send, "m_isGhost") == 0)
    {
        delete g_hGhostTimer[client];
        RequestFrame(Frame_ApplyInfectedHealth, userid);
    }
    else
    {
        Mutiny_PrintHintText(client, "%t", "Core_GhostSpawnFail");
    }
}

public void Frame_GhostWarpToSafeSpot(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client) || GetEntProp(client, Prop_Send, "m_isGhost") != 1)
    {
        return;
    }

    if (!WarpInfectedNearSurvivors(client, false))
    {
        Mutiny_PrintHintText(client, "%t", "Core_WarpNoSpot");
    }
}

public void Frame_AliveSITryFarWarp(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client) || GetEntProp(client, Prop_Send, "m_isGhost") == 1)
    {
        return;
    }
    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    bool isStuck = IsClientStuckOrUnreachable(client, 3000.0);

    if (zc == MUTINY_ZC_TANK)
    {
        if (!isStuck)
        {
            return;
        }
        if (!WarpInfectedNearSurvivors(client, false) && g_bHasNativeWarpStuck)
        {
            L4D_WarpToValidPositionIfStuck(client);
        }
        return;
    }

    float farDist = g_cvFarWarpDist.FloatValue;
    if (!isStuck && farDist <= 0.0)
    {
        return;
    }

    int nearestSurv = 0;
    float dist = GetNearestAliveSurvivorDistance(client, nearestSurv);
    if (!isStuck && dist < farDist)
    {
        return;
    }
    if (IsInfectedPinningAnyone(client))
    {
        return;
    }

    if (!isStuck)
    {
        float curPos[3];
        GetClientAbsOrigin(client, curPos);
        if (IsPositionVisibleToAnySurvivor(curPos, 0.0))
        {
            Mutiny_PrintHintText(client, "%t", "Core_WarpInSight");
            return;
        }
    }

    if (!WarpInfectedNearSurvivors(client, false))
    {
        Mutiny_PrintHintText(client, "%t", "Core_WarpNoHiddenSpot");
    }
}

float GetNearestAliveSurvivorDistance(int client, int &nearestSurv)
{
    nearestSurv = 0;
    float clientPos[3], survPos[3];
    GetClientAbsOrigin(client, clientPos);

    float minDist = 999999.0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, survPos);
        float d = GetVectorDistance(clientPos, survPos);
        if (d < minDist)
        {
            minDist = d;
            nearestSurv = i;
        }
    }
    return (nearestSurv > 0) ? minDist : -1.0;
}

bool IsInfectedPinningAnyone(int infected)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        if (GetEntPropEnt(i, Prop_Send, "m_tongueOwner") == infected) return true;
        if (GetEntPropEnt(i, Prop_Send, "m_pounceAttacker") == infected) return true;
        if (GetEntPropEnt(i, Prop_Send, "m_jockeyAttacker") == infected) return true;
        if (GetEntPropEnt(i, Prop_Send, "m_carryAttacker") == infected) return true;
        if (GetEntPropEnt(i, Prop_Send, "m_pummelAttacker") == infected) return true;
    }
    return false;
}

bool WarpInfectedNearSurvivors(int client, bool isAuto)
{
    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    if (zc != MUTINY_ZC_TANK && (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER))
    {
        zc = g_iTargetClass[client];
        if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
        {
            zc = MUTINY_ZC_HUNTER;
        }
    }

    int refSurvivor = FindBestAliveTeammateForTeleport(0);
    if (refSurvivor <= 0)
    {
        refSurvivor = FindRandomAliveSurvivor();
    }
    if (refSurvivor <= 0)
    {
        return false;
    }

    bool isGhost = (GetEntProp(client, Prop_Send, "m_isGhost") == 1);
    float spawnPos[3];
    if (!FindGhostSpawnNearSurvivor(refSurvivor, zc, spawnPos, isGhost))
    {
        return false;
    }

    TeleportEntity(client, spawnPos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
    g_fFarFromSurvSince[client] = 0.0;
    g_fNextFarWarpTime[client] = GetGameTime() + g_cvFarWarpCooldown.FloatValue;

    if (isAuto)
    {
        Mutiny_PrintHintText(client, "%t", isGhost ? "Core_FarWarpAutoGhost" : "Core_FarWarpAutoLive");
    }
    else
    {
        Mutiny_PrintHintText(client, "%t", isGhost ? "Core_FarWarpManualGhost" : "Core_FarWarpManualLive");
    }
    return true;
}

public void Frame_GhostCycleClass(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client) || GetEntProp(client, Prop_Send, "m_isGhost") != 1)
    {
        return;
    }

    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    zc++;
    if (zc > MUTINY_ZC_CHARGER || zc < MUTINY_ZC_SMOKER)
    {
        zc = MUTINY_ZC_SMOKER;
    }
    g_iTargetClass[client] = zc;
    SafeSetInfectedClass(client, zc);
    SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);

    char zName[32];
    Mutiny_GetZombieName(zc, zName, sizeof(zName));
    Mutiny_PrintHintText(client, "%t", "Core_GhostClassSwitched", zName);
}

