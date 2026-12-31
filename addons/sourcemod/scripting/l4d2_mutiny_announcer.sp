#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <l4d2_mutiny>

public Plugin myinfo =
{
    name        = "Left4Mutiny - Fun Announcer & Finale Stats",
    author      = "早八时睡觉的你",
    description = "娱乐播报、彩蛋吐槽与救援通关结算统计：反水预警、复仇高光、落地成盒调侃、聊天框+控制台战绩颁奖与 !mstats",
    version     = L4D2_MUTINY_VERSION,
    url         = "https://github.com/PureAmaya/Left4Mutiny"
};

#define SOUND_WARN   "ui/menu_countdown.wav"
#define SOUND_START  "ui/beep_synthtone01.wav"
#define SOUND_CHEER  "ui/pickup_secret01.wav"

enum struct MutinyStatRecord
{
    char key[64];
    char name[64];
    int  turns;          // 反水总次数
    int  tankTurns;      // 驾驶坦克次数
    int  pins;           // 作为人类特感控住队友次数
    int  siDmg;          // 作为人类特感对幸存者造成的总伤害
    int  siDeaths;       // 作为人类特感阵亡次数
    int  instaDeaths;    // 落地成盒次数 (<=3.5秒被秒)
    int  humanSIKills;   // 作为幸存者击杀人类反水特感次数
    int  revengeHits;    // 复仇精准命中仇人次数
    int  oobSaved;       // 被 Charger 撞飞出界被救次数
    int  witchCleanKills;// 无伤秒杀 Witch 次数
}

ConVar g_cvEnable;
ConVar g_cvSound;
ConVar g_cvEasterEgg;
ConVar g_cvPinCooldown;
ConVar g_cvFinaleStats;
ConVar g_cvChapterStats;

float g_fSpawnTime[MAXPLAYERS + 1];
float g_fLastPinMsgTime = 0.0;
bool  g_bFinaleStatsShown = false;

// Campaign-wide Mutiny entertainment statistics keyed by Steam AccountID / SteamID
ArrayList g_hStatList = null;
StringMap g_hStatMap  = null;
StringMap g_hDamagedWitches = null;

public void OnPluginStart()
{
    LoadTranslations("l4d2_mutiny.phrases");

    g_hStatList = new ArrayList(sizeof(MutinyStatRecord));
    g_hStatMap  = new StringMap();
    g_hDamagedWitches = new StringMap();

    g_cvEnable       = CreateConVar("l4d2_mutiny_announce_enable", "1", "是否启用全房娱乐趣味播报", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvSound        = CreateConVar("l4d2_mutiny_announce_sound", "0", "播报时是否播放趣味提示音效 (0=静音[默认], 1=播放)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvEasterEgg    = CreateConVar("l4d2_mutiny_announce_easter_egg", "0", "是否启用彩蛋吐槽 (复仇成功高光/落地成盒3秒被秒/控人调侃, 0=关闭[默认], 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvPinCooldown  = CreateConVar("l4d2_mutiny_announce_pin_cooldown", "8.0", "特感控人吐槽播报的最小间隔(秒，防刷屏)", FCVAR_NOTIFY, true, 1.0, true, 60.0);
    g_cvFinaleStats  = CreateConVar("l4d2_mutiny_stats_on_finale", "1", "救援完毕结算时是否展示本战役反水娱乐统计与颁奖 (聊天框+控制台详表)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvChapterStats = CreateConVar("l4d2_mutiny_stats_on_chapter_end", "1", "每小关过关(map_transition)时是否也播报一次当前累计反水统计 (0=仅救援结局, 1=每关都展示[默认])", FCVAR_NOTIFY, true, 0.0, true, 1.0);

    AutoExecConfig(true, "l4d2_mutiny_announcer");

    RegConsoleCmd("sm_mstats",       Cmd_ShowStats, "查看当前战役反水战绩统计");
    RegConsoleCmd("sm_mutiny_stats", Cmd_ShowStats, "查看当前战役反水战绩统计");

    HookEvent("player_spawn",        Event_PlayerSpawn);
    HookEvent("player_hurt",         Event_PlayerHurt);
    HookEvent("player_incapacitated",Event_PlayerIncap);
    HookEvent("player_death",        Event_PlayerDeath);
    HookEvent("witch_killed",        Event_WitchKilled);
    HookEvent("lunge_pounce",        Event_SpecialPin);
    HookEvent("jockey_ride",         Event_SpecialPin);
    HookEvent("tongue_grab",         Event_SpecialPin);
    HookEvent("charger_carry_start", Event_SpecialPin);
    HookEvent("finale_win",          Event_FinaleWin, EventHookMode_PostNoCopy);
    HookEvent("finale_vehicle_leaving", Event_FinaleWin, EventHookMode_PostNoCopy);
    HookEvent("map_transition",      Event_MapTransition, EventHookMode_PostNoCopy);
    HookEvent("round_start",         Event_RoundStart, EventHookMode_PostNoCopy);
}

public void OnMapStart()
{
    PrecacheSound(SOUND_WARN, true);
    PrecacheSound(SOUND_START, true);
    PrecacheSound(SOUND_CHEER, true);
    g_bFinaleStatsShown = false;
}

public void OnClientPutInServer(int client)
{
    if (Mutiny_IsValidHuman(client))
    {
        RefreshExistingStatName(client);
    }
}

public void OnClientAuthorized(int client, const char[] auth)
{
    if (Mutiny_IsValidHuman(client))
    {
        RefreshExistingStatName(client);
    }
}

public void OnClientDisconnect(int client)
{
    g_fSpawnTime[client] = 0.0;
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    g_bFinaleStatsShown = false;
    g_hDamagedWitches.Clear();
}

public void Event_MapTransition(Event event, const char[] name, bool dontBroadcast)
{
    g_hDamagedWitches.Clear();
    if (g_cvChapterStats.BoolValue && HasAnyMutinyActivity())
    {
        BroadcastCampaignStats("Ann_Title_Chapter");
    }
}

public void Event_FinaleWin(Event event, const char[] name, bool dontBroadcast)
{
    if (g_bFinaleStatsShown || !g_cvFinaleStats.BoolValue)
    {
        return;
    }
    g_bFinaleStatsShown = true;

    if (HasAnyMutinyActivity())
    {
        // Slight delay so it appears right during the rescue completion & credits transition
        CreateTimer(1.0, Timer_ShowFinaleStats, _, TIMER_FLAG_NO_MAPCHANGE);
    }
}

public Action Timer_ShowFinaleStats(Handle timer)
{
    BroadcastCampaignStats("Ann_Title_Finale");
    ResetAllCampaignStats();
    return Plugin_Stop;
}

public Action Cmd_ShowStats(int client, int args)
{
    if (client == 0 || GetCmdReplySource() == SM_REPLY_TO_CONSOLE)
    {
        PrintStatsTableToConsole(client, "Ann_Title_CurrentTable");
        return Plugin_Handled;
    }
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;

    if (!HasAnyMutinyActivity())
    {
        Mutiny_PrintToChatTag(client, "%t", "Ann_NoActivity");
        return Plugin_Handled;
    }

    PrintStatsSummaryToClient(client, "Ann_Title_Current");
    PrintStatsTableToConsole(client, "Ann_Title_CurrentTable");
    Mutiny_PrintToChatTag(client, "%t", "Ann_ConsoleHint");
    return Plugin_Handled;
}

// ============================================================================
// Persistent SteamID-Keyed Stats Helpers
// ============================================================================
bool GetPlayerStatKey(int client, char[] key, int maxlen)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return false;
    }
    int accountId = GetSteamAccountID(client, false);
    if (accountId > 0)
    {
        FormatEx(key, maxlen, "u:%d", accountId);
        return true;
    }
    char auth[48];
    if (GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth), false) && auth[0] != '\0')
    {
        FormatEx(key, maxlen, "s:%s", auth);
        return true;
    }
    char name[64];
    GetClientName(client, name, sizeof(name));
    FormatEx(key, maxlen, "n:%s", name);
    return true;
}

int GetOrCreateStatIndex(int client, bool createIfMissing = true)
{
    char key[64];
    if (!GetPlayerStatKey(client, key, sizeof(key)))
    {
        return -1;
    }

    int idx = -1;
    if (g_hStatMap.GetValue(key, idx) && idx >= 0 && idx < g_hStatList.Length)
    {
        MutinyStatRecord rec;
        g_hStatList.GetArray(idx, rec);
        GetClientName(client, rec.name, sizeof(rec.name));
        g_hStatList.SetArray(idx, rec);
        return idx;
    }

    if (!createIfMissing)
    {
        return -1;
    }

    MutinyStatRecord rec;
    strcopy(rec.key, sizeof(rec.key), key);
    GetClientName(client, rec.name, sizeof(rec.name));
    idx = g_hStatList.PushArray(rec);
    g_hStatMap.SetValue(key, idx);
    return idx;
}

void RefreshExistingStatName(int client)
{
    GetOrCreateStatIndex(client, false);
}

bool IsStatKeyOnline(const char[] key)
{
    char curKey[64];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;
        if (GetPlayerStatKey(i, curKey, sizeof(curKey)) && StrEqual(curKey, key))
        {
            return true;
        }
    }
    return false;
}

void FormatStatDisplayName(int langClient, const char[] key, const char[] name, char[] out, int maxlen)
{
    if (IsStatKeyOnline(key))
    {
        strcopy(out, maxlen, name);
    }
    else
    {
        FormatEx(out, maxlen, "%T", "Status_NameLeft", langClient, name);
    }
}

// ============================================================================
// Core Forwards
// ============================================================================
public void Mutiny_OnPreAnnounce(int client, MutinyReason reason, int zombieClass, float delaySeconds)
{
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue || !Mutiny_IsValidHuman(client)) return;

    char zName[32];
    Mutiny_GetZombieName(zombieClass, zName, sizeof(zName));
    int secs = RoundToCeil(delaySeconds);

    if (secs > 0)
    {
        Mutiny_PrintToChatAllTag("%t", "PreAnnounce_Voluntary", client, zName, secs);
        Mutiny_PrintCenterTextAll("%t", "Ann_PreWarn_DelayCenter", client, secs, zName);
        Mutiny_PrintHintTextToAll("%t", "Ann_PreWarn_DelayHint", client, zName, secs);
    }
    else
    {
        Mutiny_PrintToChatAllTag("%t", "Ann_PreWarn_NowChat", client, zName);
        Mutiny_PrintCenterTextAll("%t", "Ann_PreWarn_NowCenter", client, zName);
        Mutiny_PrintHintTextToAll("%t", "Ann_PreWarn_NowHint", client, zName);
    }
    PlayFunSound(SOUND_WARN);
}

public void Mutiny_OnStartPost(int client, MutinyReason reason, int zombieClass, float duration)
{
    if (!Mutiny_IsValidHuman(client)) return;

    int idx = GetOrCreateStatIndex(client, true);
    if (idx != -1)
    {
        MutinyStatRecord rec;
        g_hStatList.GetArray(idx, rec);
        rec.turns++;
        if (reason == MutinyReason_TankTakeOver || zombieClass == MUTINY_ZC_TANK)
        {
            rec.tankTurns++;
        }
        g_hStatList.SetArray(idx, rec);
    }

    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue) return;

    char zName[32];
    Mutiny_GetZombieName(zombieClass, zName, sizeof(zName));

    switch (reason)
    {
        case MutinyReason_Voluntary:
        {
            Mutiny_PrintToChatAllTag("%t", "Start_Voluntary", client, zName);
            Mutiny_PrintCenterTextAll("%t", "Ann_Start_VolCenter", client, zName);
            Mutiny_PrintHintTextToAll("%t", "Ann_Start_VolHint", client, zName);
        }
        case MutinyReason_TankTakeOver:
        {
            Mutiny_PrintToChatAllTag("%t", "Start_Tank", client);
            Mutiny_PrintCenterTextAll("%t", "Ann_Start_TankCenter", client);
            Mutiny_PrintHintTextToAll("%t", "Ann_Start_TankHint", client);
        }
        case MutinyReason_DeathRevenge:
        {
            int killer = GetClientOfUserId(Mutiny_GetKillerUserId(client));
            if (Mutiny_IsValidHuman(killer))
            {
                Mutiny_PrintToChatAllTag("%t", "Start_Revenge_TK", client, killer, zName);
                Mutiny_PrintCenterTextAll("%t", "Ann_Start_RevTKCenter", client, zName);
                Mutiny_PrintHintTextToAll("%t", "Ann_Start_RevTKHint", client, zName);
            }
            else
            {
                Mutiny_PrintToChatAllTag("%t", "Start_Revenge_Any", client, zName);
                Mutiny_PrintCenterTextAll("%t", "Ann_Start_RevAnyCenter", client, zName);
                Mutiny_PrintHintTextToAll("%t", "Ann_Start_RevAnyHint", client, zName);
            }
        }
        case MutinyReason_FFKing:
        {
            Mutiny_PrintToChatAllTag("%t", "Start_FFKing", client, zName);
            Mutiny_PrintCenterTextAll("%t", "Ann_Start_FFCenter", client, zName);
            Mutiny_PrintHintTextToAll("%t", "Ann_Start_FFHint", client, zName);
        }
        default:
        {
            Mutiny_PrintToChatAllTag("%t", "Ann_Start_DefaultChat", client, zName);
            Mutiny_PrintCenterTextAll("%t", "Ann_Start_VolCenter", client, zName);
            Mutiny_PrintHintTextToAll("%t", "Ann_Start_VolHint", client, zName);
        }
    }

    PlayFunSound(SOUND_START);
}

public void Mutiny_OnEnd(int client, MutinyReason reason, MutinyReturnReason returnReason, int deathCount)
{
    if (!g_cvEnable.BoolValue || !Mutiny_IsValidHuman(client)) return;
    if (returnReason == MutinyReturn_Disconnect || returnReason == MutinyReturn_RoundEnd || returnReason == MutinyReturn_TankHandToAI) return;

    if (returnReason == MutinyReturn_SafeRoomAllIn)
    {
        Mutiny_PrintToChatAllTag("%t", "Return_SafeRoom", client);
    }
    else
    {
        Mutiny_PrintToChatAllTag("%t", "Return_Normal", client);
    }
}

public void Mutiny_OnChargerOOBSaved(int victim, int charger)
{
    if (Mutiny_IsValidHuman(victim))
    {
        int idx = GetOrCreateStatIndex(victim, true);
        if (idx != -1)
        {
            MutinyStatRecord rec;
            g_hStatList.GetArray(idx, rec);
            rec.oobSaved++;
            g_hStatList.SetArray(idx, rec);
        }
    }
}

// ============================================================================
// Combat Events & Easter Eggs
// ============================================================================
public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
    if (!LibraryExists("l4d2_mutiny_core")) return;
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (Mutiny_IsValidHuman(client) && Mutiny_IsMutinied(client) && GetClientTeam(client) == MUTINY_TEAM_INFECTED)
    {
        g_fSpawnTime[client] = GetGameTime();
    }
}

void MarkWitchDealtDamage(int victim, int attackerEnt)
{
    if (!Mutiny_IsValidClient(victim) || GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR)
    {
        return;
    }
    if (attackerEnt <= MaxClients || !IsValidEntity(attackerEnt))
    {
        return;
    }
    char cls[32];
    GetEntityClassname(attackerEnt, cls, sizeof(cls));
    if (!StrEqual(cls, "witch", false))
    {
        return;
    }

    char witchKey[24];
    FormatEx(witchKey, sizeof(witchKey), "%d", EntIndexToEntRef(attackerEnt));
    g_hDamagedWitches.SetValue(witchKey, 1);
}

public void Event_PlayerIncap(Event event, const char[] name, bool dontBroadcast)
{
    int victim = GetClientOfUserId(event.GetInt("userid"));
    MarkWitchDealtDamage(victim, event.GetInt("attackerentid"));
}

public void Event_WitchKilled(Event event, const char[] name, bool dontBroadcast)
{
    if (LibraryExists("l4d2_mutiny_core") && !Mutiny_IsEnabled()) return;

    int witchEnt = event.GetInt("witchid");
    bool dealtDmg = false;
    if (witchEnt > MaxClients && IsValidEntity(witchEnt))
    {
        char witchKey[24];
        FormatEx(witchKey, sizeof(witchKey), "%d", EntIndexToEntRef(witchEnt));
        int val = 0;
        if (g_hDamagedWitches.GetValue(witchKey, val))
        {
            dealtDmg = true;
            g_hDamagedWitches.Remove(witchKey);
        }
    }

    if (dealtDmg)
    {
        return;
    }

    int killer = GetClientOfUserId(event.GetInt("userid"));
    if (Mutiny_IsValidHuman(killer) && GetClientTeam(killer) == MUTINY_TEAM_SURVIVOR)
    {
        int idx = GetOrCreateStatIndex(killer, true);
        if (idx != -1)
        {
            MutinyStatRecord rec;
            g_hStatList.GetArray(idx, rec);
            rec.witchCleanKills++;
            g_hStatList.SetArray(idx, rec);
        }
    }
}

public void Event_PlayerHurt(Event event, const char[] name, bool dontBroadcast)
{
    int victim = GetClientOfUserId(event.GetInt("userid"));
    MarkWitchDealtDamage(victim, event.GetInt("attackerentid"));

    if (!LibraryExists("l4d2_mutiny_core")) return;
    int attacker = GetClientOfUserId(event.GetInt("attacker"));
    if (!Mutiny_IsValidHuman(attacker) || !Mutiny_IsMutinied(attacker) || !Mutiny_IsValidClient(victim))
    {
        return;
    }
    if (GetClientTeam(attacker) == MUTINY_TEAM_INFECTED && GetClientTeam(victim) == MUTINY_TEAM_SURVIVOR)
    {
        int dmg = event.GetInt("dmg_health");
        if (dmg > 0)
        {
            int idx = GetOrCreateStatIndex(attacker, true);
            if (idx != -1)
            {
                MutinyStatRecord rec;
                g_hStatList.GetArray(idx, rec);
                rec.siDmg += dmg;
                g_hStatList.SetArray(idx, rec);
            }
        }
    }
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    int victim = GetClientOfUserId(event.GetInt("userid"));
    MarkWitchDealtDamage(victim, event.GetInt("attackerentid"));

    if (!LibraryExists("l4d2_mutiny_core")) return;
    int attacker = GetClientOfUserId(event.GetInt("attacker"));

    if (!Mutiny_IsValidHuman(victim) || !Mutiny_IsMutinied(victim) || GetClientTeam(victim) != MUTINY_TEAM_INFECTED)
    {
        return;
    }

    int vIdx = GetOrCreateStatIndex(victim, true);
    if (vIdx != -1)
    {
        MutinyStatRecord rec;
        g_hStatList.GetArray(vIdx, rec);
        rec.siDeaths++;
        g_hStatList.SetArray(vIdx, rec);
    }

    if (Mutiny_IsValidHuman(attacker) && GetClientTeam(attacker) == MUTINY_TEAM_SURVIVOR)
    {
        int aIdx = GetOrCreateStatIndex(attacker, true);
        if (aIdx != -1)
        {
            MutinyStatRecord rec;
            g_hStatList.GetArray(aIdx, rec);
            rec.humanSIKills++;
            g_hStatList.SetArray(aIdx, rec);
        }
    }

    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue || !g_cvEasterEgg.BoolValue) return;

    // "落地成盒" easter egg: died within 3.5 seconds of materializing
    float aliveSec = GetGameTime() - g_fSpawnTime[victim];
    if (g_fSpawnTime[victim] > 0.0 && aliveSec > 0.1 && aliveSec <= 3.5 && Mutiny_IsValidClient(attacker) && GetClientTeam(attacker) == MUTINY_TEAM_SURVIVOR)
    {
        if (vIdx != -1)
        {
            MutinyStatRecord rec;
            g_hStatList.GetArray(vIdx, rec);
            rec.instaDeaths++;
            g_hStatList.SetArray(vIdx, rec);
        }
        Mutiny_PrintToChatAllTag("%t", "Ann_Easter_InstaDeath", victim, aliveSec, attacker);
    }
}

public void Event_SpecialPin(Event event, const char[] name, bool dontBroadcast)
{
    if (!LibraryExists("l4d2_mutiny_core")) return;
    int attacker = GetClientOfUserId(event.GetInt("userid"));
    int victim   = GetClientOfUserId(event.GetInt("victim"));

    if (!Mutiny_IsValidHuman(attacker) || !Mutiny_IsMutinied(attacker) || !Mutiny_IsValidClient(victim))
    {
        return;
    }

    int aIdx = GetOrCreateStatIndex(attacker, true);
    if (aIdx != -1)
    {
        MutinyStatRecord rec;
        g_hStatList.GetArray(aIdx, rec);
        rec.pins++;
        g_hStatList.SetArray(aIdx, rec);
    }

    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue || !g_cvEasterEgg.BoolValue) return;

    int killerUid = Mutiny_GetKillerUserId(attacker);
    if (killerUid != 0 && killerUid == GetClientUserId(victim))
    {
        if (aIdx != -1)
        {
            MutinyStatRecord rec;
            g_hStatList.GetArray(aIdx, rec);
            rec.revengeHits++;
            g_hStatList.SetArray(aIdx, rec);
        }
        Mutiny_PrintToChatAllTag("%t", "Ann_Easter_RevengeHit", attacker, victim);
        PlayFunSound(SOUND_CHEER);
        return;
    }

    float now = GetGameTime();
    if ((now - g_fLastPinMsgTime) >= g_cvPinCooldown.FloatValue)
    {
        g_fLastPinMsgTime = now;
        Mutiny_PrintToChatAllTag("%t", "Ann_Easter_Pin", attacker, victim);
    }
}

// ============================================================================
// Finale / Campaign Stats Display (Chat + Console)
// ============================================================================
enum MutinyStatField
{
    StatField_Turns = 0,
    StatField_TankTurns,
    StatField_Pins,
    StatField_SIDmg,
    StatField_InstaDeaths,
    StatField_HumanSIKills,
    StatField_OOBSaved,
    StatField_WitchCleanKills
};

int GetStatFieldValue(const MutinyStatRecord rec, MutinyStatField field)
{
    switch (field)
    {
        case StatField_Turns:           return rec.turns;
        case StatField_TankTurns:       return rec.tankTurns;
        case StatField_Pins:            return rec.pins;
        case StatField_SIDmg:           return rec.siDmg;
        case StatField_InstaDeaths:     return rec.instaDeaths;
        case StatField_HumanSIKills:    return rec.humanSIKills;
        case StatField_OOBSaved:        return rec.oobSaved;
        case StatField_WitchCleanKills: return rec.witchCleanKills;
    }
    return 0;
}

int FindTopStatIndex(MutinyStatField field)
{
    int best = -1;
    int bestVal = 0;
    int len = g_hStatList.Length;
    MutinyStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hStatList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        int val = GetStatFieldValue(rec, field);
        if (val > bestVal)
        {
            bestVal = val;
            best = i;
        }
    }
    return best;
}

void BroadcastCampaignStats(const char[] titlePhrase)
{
    int topTraitor = FindTopStatIndex(StatField_Turns);
    int topDmg     = FindTopStatIndex(StatField_SIDmg);
    int topPins    = FindTopStatIndex(StatField_Pins);
    int topHero    = FindTopStatIndex(StatField_HumanSIKills);
    int topTank    = FindTopStatIndex(StatField_TankTurns);
    int topFeeder  = FindTopStatIndex(StatField_InstaDeaths);
    int topWitch   = FindTopStatIndex(StatField_WitchCleanKills);

    MutinyStatRecord rec;
    char dispName[80], title[96];

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;

        FormatEx(title, sizeof(title), "%T", titlePhrase, i);
        Mutiny_PrintToChat(i, "{green}================ %s ================{default}", title);
        if (topTraitor != -1)
        {
            g_hStatList.GetArray(topTraitor, rec);
            FormatStatDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Ann_Award_Traitor", dispName, rec.turns);
        }
        if (topDmg != -1)
        {
            g_hStatList.GetArray(topDmg, rec);
            FormatStatDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Ann_Award_Dmg", dispName, rec.siDmg, rec.pins);
        }
        else if (topPins != -1)
        {
            g_hStatList.GetArray(topPins, rec);
            FormatStatDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Ann_Award_Pins", dispName, rec.pins);
        }
        if (topHero != -1)
        {
            g_hStatList.GetArray(topHero, rec);
            FormatStatDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Ann_Award_Hero", dispName, rec.humanSIKills);
        }
        if (topTank != -1)
        {
            g_hStatList.GetArray(topTank, rec);
            FormatStatDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Ann_Award_Tank", dispName, rec.tankTurns);
        }
        if (topFeeder != -1)
        {
            g_hStatList.GetArray(topFeeder, rec);
            FormatStatDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Ann_Award_InstaDeath", dispName, rec.instaDeaths);
        }
        if (topWitch != -1)
        {
            g_hStatList.GetArray(topWitch, rec);
            FormatStatDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Ann_Award_Witch", dispName, rec.witchCleanKills);
        }
        Mutiny_PrintToChat(i, "{green}===================================================={default}");
        PrintStatsTableToConsole(i, titlePhrase);
    }
    PlayFunSound(SOUND_CHEER);
}

void PrintStatsSummaryToClient(int client, const char[] titlePhrase)
{
    int topTraitor = FindTopStatIndex(StatField_Turns);
    int topDmg     = FindTopStatIndex(StatField_SIDmg);
    int topHero    = FindTopStatIndex(StatField_HumanSIKills);
    int topTank    = FindTopStatIndex(StatField_TankTurns);
    int topFeeder  = FindTopStatIndex(StatField_InstaDeaths);
    int topOOB     = FindTopStatIndex(StatField_OOBSaved);
    int topWitch   = FindTopStatIndex(StatField_WitchCleanKills);

    MutinyStatRecord rec;
    char dispName[80], title[96];
    FormatEx(title, sizeof(title), "%T", titlePhrase, client);
    Mutiny_PrintToChat(client, "{green}=== %s ==={default}", title);
    if (topTraitor != -1)
    {
        g_hStatList.GetArray(topTraitor, rec);
        FormatStatDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Ann_Short_Traitor", dispName, rec.turns);
    }
    if (topDmg != -1)
    {
        g_hStatList.GetArray(topDmg, rec);
        FormatStatDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Ann_Short_Dmg", dispName, rec.siDmg, rec.pins);
    }
    if (topHero != -1)
    {
        g_hStatList.GetArray(topHero, rec);
        FormatStatDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Ann_Short_Hero", dispName, rec.humanSIKills);
    }
    if (topTank != -1)
    {
        g_hStatList.GetArray(topTank, rec);
        FormatStatDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Ann_Short_Tank", dispName, rec.tankTurns);
    }
    if (topFeeder != -1)
    {
        g_hStatList.GetArray(topFeeder, rec);
        FormatStatDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Ann_Short_InstaDeath", dispName, rec.instaDeaths);
    }
    if (topOOB != -1)
    {
        g_hStatList.GetArray(topOOB, rec);
        FormatStatDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Ann_Short_OOB", dispName, rec.oobSaved);
    }
    if (topWitch != -1)
    {
        g_hStatList.GetArray(topWitch, rec);
        FormatStatDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Ann_Short_Witch", dispName, rec.witchCleanKills);
    }

    int myIdx = GetOrCreateStatIndex(client, false);
    if (myIdx != -1)
    {
        g_hStatList.GetArray(myIdx, rec);
        Mutiny_PrintToChat(client, "%t", "Ann_SelfStats",
            rec.turns, rec.siDmg, rec.pins, rec.humanSIKills);
    }
    else
    {
        Mutiny_PrintToChat(client, "%t", "Ann_SelfStats", 0, 0, 0, 0);
    }
}

void PrintStatsTableToConsole(int client, const char[] titlePhrase)
{
    int lang = (client > 0) ? client : LANG_SERVER;
    char title[96], header[128], stOnline[24], stLeft[24];
    FormatEx(title, sizeof(title), "%T", titlePhrase, lang);
    FormatEx(header, sizeof(header), "%T", "Ann_Console_Header", lang);
    FormatEx(stOnline, sizeof(stOnline), "%T", "Status_Online", lang);
    FormatEx(stLeft, sizeof(stLeft), "%T", "Status_Left", lang);

    PrintLine(client, "=====================================================================================");
    PrintLine(client, " %s", title);
    PrintLine(client, " %s", header);
    PrintLine(client, "-------------------------------------------------------------------------------------");
    int len = g_hStatList.Length;
    MutinyStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hStatList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        if (rec.turns == 0 && rec.humanSIKills == 0 && rec.oobSaved == 0 && rec.witchCleanKills == 0) continue;
        PrintLine(client, " %-22s | %-6s | %4d | %4d | %6d | %4d | %4d | %6d | %4d",
            rec.name, IsStatKeyOnline(rec.key) ? stOnline : stLeft,
            rec.turns, rec.tankTurns, rec.siDmg,
            rec.pins, rec.instaDeaths, rec.humanSIKills, rec.witchCleanKills);
    }
    PrintLine(client, "=====================================================================================");
}

void PrintLine(int client, const char[] fmt, any ...)
{
    char buf[256];
    VFormat(buf, sizeof(buf), fmt, 3);
    if (client == 0) ReplyToCommand(client, "%s", buf);
    else PrintToConsole(client, "%s", buf);
}

bool HasAnyMutinyActivity()
{
    int len = g_hStatList.Length;
    MutinyStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hStatList.GetArray(i, rec);
        if (rec.turns > 0 || rec.humanSIKills > 0 || rec.oobSaved > 0 || rec.witchCleanKills > 0)
        {
            return true;
        }
    }
    return false;
}

void ResetAllCampaignStats()
{
    g_hStatList.Clear();
    g_hStatMap.Clear();
    g_hDamagedWitches.Clear();
}

void PlayFunSound(const char[] sound)
{
    if (!g_cvSound.BoolValue) return;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (Mutiny_IsValidHuman(i))
        {
            EmitSoundToClient(i, sound);
        }
    }
}
