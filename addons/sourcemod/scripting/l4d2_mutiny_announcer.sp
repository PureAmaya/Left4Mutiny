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
        BroadcastCampaignStats("本关累计反水娱乐战报");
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
    BroadcastCampaignStats("救援成功！本战役反水娱乐结算");
    ResetAllCampaignStats();
    return Plugin_Stop;
}

public Action Cmd_ShowStats(int client, int args)
{
    if (client == 0 || GetCmdReplySource() == SM_REPLY_TO_CONSOLE)
    {
        PrintStatsTableToConsole(client, "当前战役反水娱乐统计");
        return Plugin_Handled;
    }
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;

    if (!HasAnyMutinyActivity())
    {
        PrintToChat(client, "%T 本战役还没有产生反水记录，快输入 \x04!mutiny\x01 整点活吧！", "Tag", client);
        return Plugin_Handled;
    }

    PrintStatsSummaryToClient(client, "当前战役反水娱乐战绩");
    PrintStatsTableToConsole(client, "当前战役反水娱乐统计");
    PrintToChat(client, "%T 详细战绩已输出至控制台（按 ~ 查看）。", "Tag", client);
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

void FormatStatDisplayName(const char[] key, const char[] name, char[] out, int maxlen)
{
    if (IsStatKeyOnline(key))
    {
        strcopy(out, maxlen, name);
    }
    else
    {
        FormatEx(out, maxlen, "%s(已退出)", name);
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
        PrintToChatAll("\x04[反水娱乐]\x01 \x03[警告] 叛变预警！\x01 \x05%N\x01 将在 \x04%d 秒后\x01成为 \x03%s\x01，全员注意背后！", client, secs, zName);
        PrintCenterTextAll("[警告] 叛变预警！%N 将在 %d 秒后成为 %s！", client, secs, zName);
        PrintHintTextToAll("[警告] 叛变预警！%N 即将变身为 %s (%d秒)...", client, zName, secs);
    }
    else
    {
        PrintToChatAll("\x04[反水娱乐]\x01 \x03[警告] 叛变预警！\x01 \x05%N\x01 即将成为 \x03%s\x01，全员注意背后！", client, zName);
        PrintCenterTextAll("[警告] 叛变预警！%N 即将成为 %s！", client, zName);
        PrintHintTextToAll("[警告] 叛变预警！%N 即将变身为 %s！", client, zName);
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
            PrintToChatAll("\x04[反水娱乐]\x01 \x03[警告] 叛变反水！\x01 \x05%N\x01 已成为 \x03%s\x01，全员注意防范！", client, zName);
            PrintCenterTextAll("[警告] 叛变反水！%N 已成为 %s！", client, zName);
            PrintHintTextToAll("[警告] 叛变反水！%N 已变身为 %s，注意防范！", client, zName);
        }
        case MutinyReason_TankTakeOver:
        {
            PrintToChatAll("\x04[反水娱乐]\x01 \x03[警告] Tank 来袭！\x01 \x05%N\x01 已接管 \x03Tank\x01，全员注意迎战！", client);
            PrintCenterTextAll("[警告] Tank 来袭！%N 已接管 Tank！", client);
            PrintHintTextToAll("[警告] Tank 来袭！%N 已接管 Tank，注意迎战！", client);
        }
        case MutinyReason_DeathRevenge:
        {
            int killer = GetClientOfUserId(Mutiny_GetKillerUserId(client));
            if (Mutiny_IsValidHuman(killer))
            {
                PrintToChatAll("\x04[反水娱乐]\x01 冤有头债有主！被 \x05%N\x01 误杀的 \x05%N\x01 已化身复仇 \x03%s\x01 降临！", killer, client, zName);
                PrintCenterTextAll("[警告] 复仇反水！%N 已成为 %s！", client, zName);
                PrintHintTextToAll("[警告] 复仇反水！%N 已变身为 %s，注意防范！", client, zName);
            }
            else
            {
                PrintToChatAll("\x04[反水娱乐]\x01 \x05%N\x01 阵亡客串，已化身为 \x03%s\x01 捣乱！", client, zName);
                PrintCenterTextAll("[警告] 阵亡客串！%N 已成为 %s！", client, zName);
                PrintHintTextToAll("[警告] 阵亡客串！%N 已变身为 %s，注意防范！", client, zName);
            }
        }
        case MutinyReason_FFKing:
        {
            PrintToChatAll("\x04[反水娱乐]\x01 全队最惨黑枪受害者 \x05%N\x01 忍无可忍，已黑化为 \x03%s\x01 展开反击！", client, zName);
            PrintCenterTextAll("[警告] 黑化反水！%N 已成为 %s！", client, zName);
            PrintHintTextToAll("[警告] 黑化反水！%N 已变身为 %s，注意防范！", client, zName);
        }
        default:
        {
            PrintToChatAll("\x04[反水娱乐]\x01 \x05%N\x01 已临时加入感染者阵营 (\x03%s\x01)！", client, zName);
            PrintCenterTextAll("[警告] 叛变反水！%N 已成为 %s！", client, zName);
            PrintHintTextToAll("[警告] 叛变反水！%N 已变身为 %s，注意防范！", client, zName);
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
        PrintToChatAll("%T %T", "Tag", LANG_SERVER, "Return_SafeRoom", LANG_SERVER, client);
    }
    else
    {
        PrintToChatAll("%T %T", "Tag", LANG_SERVER, "Return_Normal", LANG_SERVER, client);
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
        PrintToChatAll("%T [瞬间阵亡] \x05%N\x01 刚变身特感仅存活 \x03%.1f 秒\x01就被 \x05%N\x01 击杀！", "Tag", LANG_SERVER, victim, aliveSec, attacker);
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
        PrintToChatAll("%T \x04[复仇成功]\x01 \x05%N\x01 精准控住了此前误杀自己的 \x05%N\x01！", "Tag", LANG_SERVER, attacker, victim);
        PlayFunSound(SOUND_CHEER);
        return;
    }

    float now = GetGameTime();
    if ((now - g_fLastPinMsgTime) >= g_cvPinCooldown.FloatValue)
    {
        g_fLastPinMsgTime = now;
        PrintToChatAll("%T [控人提示] \x05%N\x01 控住了 \x05%N\x01，大家快去支援！", "Tag", LANG_SERVER, attacker, victim);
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

void BroadcastCampaignStats(const char[] title)
{
    int topTraitor = FindTopStatIndex(StatField_Turns);
    int topDmg     = FindTopStatIndex(StatField_SIDmg);
    int topPins    = FindTopStatIndex(StatField_Pins);
    int topHero    = FindTopStatIndex(StatField_HumanSIKills);
    int topTank    = FindTopStatIndex(StatField_TankTurns);
    int topFeeder  = FindTopStatIndex(StatField_InstaDeaths);
    int topWitch   = FindTopStatIndex(StatField_WitchCleanKills);

    MutinyStatRecord rec;
    char dispName[80];
    PrintToChatAll("\x04================ %s ================\x01", title);
    if (topTraitor != -1)
    {
        g_hStatList.GetArray(topTraitor, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChatAll(" * \x04头号大叛徒\x01: \x05%s\x01 (累计反水 \x03%d 次\x01)", dispName, rec.turns);
    }
    if (topDmg != -1)
    {
        g_hStatList.GetArray(topDmg, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChatAll(" * \x04最佳折磨王\x01: \x05%s\x01 (特感输出 \x03%d 伤害\x01, 控人 %d 次)", dispName, rec.siDmg, rec.pins);
    }
    else if (topPins != -1)
    {
        g_hStatList.GetArray(topPins, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChatAll(" * \x04控人大师\x01: \x05%s\x01 (精准控住队友 \x03%d 次\x01)", dispName, rec.pins);
    }
    if (topHero != -1)
    {
        g_hStatList.GetArray(topHero, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChatAll(" * \x04反内鬼英雄\x01: \x05%s\x01 (击杀人类特感 \x03%d 次\x01)", dispName, rec.humanSIKills);
    }
    if (topTank != -1)
    {
        g_hStatList.GetArray(topTank, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChatAll(" * \x04坦克老司机\x01: \x05%s\x01 (驾驶 Tank \x03%d 次\x01)", dispName, rec.tankTurns);
    }
    if (topFeeder != -1)
    {
        g_hStatList.GetArray(topFeeder, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChatAll(" * \x04落地成盒王\x01: \x05%s\x01 (瞬间被秒 \x03%d 次\x01)", dispName, rec.instaDeaths);
    }
    if (topWitch != -1)
    {
        g_hStatList.GetArray(topWitch, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChatAll(" * \x04秒妹高手\x01: \x05%s\x01 (无伤击杀 Witch \x03%d 次\x01)", dispName, rec.witchCleanKills);
    }
    PrintToChatAll("\x04====================================================\x01");

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;
        PrintStatsTableToConsole(i, title);
    }
    PlayFunSound(SOUND_CHEER);
}

void PrintStatsSummaryToClient(int client, const char[] title)
{
    int topTraitor = FindTopStatIndex(StatField_Turns);
    int topDmg     = FindTopStatIndex(StatField_SIDmg);
    int topHero    = FindTopStatIndex(StatField_HumanSIKills);
    int topTank    = FindTopStatIndex(StatField_TankTurns);
    int topFeeder  = FindTopStatIndex(StatField_InstaDeaths);
    int topOOB     = FindTopStatIndex(StatField_OOBSaved);
    int topWitch   = FindTopStatIndex(StatField_WitchCleanKills);

    MutinyStatRecord rec;
    char dispName[80];
    PrintToChat(client, "\x04=== %s ===\x01", title);
    if (topTraitor != -1)
    {
        g_hStatList.GetArray(topTraitor, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChat(client, " * \x04头号大叛徒\x01: \x05%s\x01 (%d次反水)", dispName, rec.turns);
    }
    if (topDmg != -1)
    {
        g_hStatList.GetArray(topDmg, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChat(client, " * \x04最佳折磨王\x01: \x05%s\x01 (%d伤害 / %d次控人)", dispName, rec.siDmg, rec.pins);
    }
    if (topHero != -1)
    {
        g_hStatList.GetArray(topHero, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChat(client, " * \x04反内鬼英雄\x01: \x05%s\x01 (击杀%d次人类特感)", dispName, rec.humanSIKills);
    }
    if (topTank != -1)
    {
        g_hStatList.GetArray(topTank, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChat(client, " * \x04坦克老司机\x01: \x05%s\x01 (驾驶 Tank %d次)", dispName, rec.tankTurns);
    }
    if (topFeeder != -1)
    {
        g_hStatList.GetArray(topFeeder, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChat(client, " * \x04落地成盒王\x01: \x05%s\x01 (%d次秒躺)", dispName, rec.instaDeaths);
    }
    if (topOOB != -1)
    {
        g_hStatList.GetArray(topOOB, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChat(client, " * \x04命大天选者\x01: \x05%s\x01 (%d次撞飞出界获救)", dispName, rec.oobSaved);
    }
    if (topWitch != -1)
    {
        g_hStatList.GetArray(topWitch, rec);
        FormatStatDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        PrintToChat(client, " * \x04秒妹高手\x01: \x05%s\x01 (无伤击杀 Witch %d次)", dispName, rec.witchCleanKills);
    }

    int myIdx = GetOrCreateStatIndex(client, false);
    if (myIdx != -1)
    {
        g_hStatList.GetArray(myIdx, rec);
        PrintToChat(client, " * 你的战绩: 反水 \x03%d\x01 次 | 特感伤 \x03%d\x01 | 控人 \x03%d\x01 | 杀内鬼 \x03%d\x01",
            rec.turns, rec.siDmg, rec.pins, rec.humanSIKills);
    }
    else
    {
        PrintToChat(client, " * 你的战绩: 反水 \x030\x01 次 | 特感伤 \x030\x01 | 控人 \x030\x01 | 杀内鬼 \x030\x01");
    }
}

void PrintStatsTableToConsole(int client, const char[] title)
{
    PrintLine(client, "=====================================================================================");
    PrintLine(client, " %s", title);
    PrintLine(client, " 玩家名                  | 状态   | 反水 | 坦克 | 特感伤 | 控人 | 秒躺 | 杀内鬼 | 秒妹");
    PrintLine(client, "-------------------------------------------------------------------------------------");
    int len = g_hStatList.Length;
    MutinyStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hStatList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        if (rec.turns == 0 && rec.humanSIKills == 0 && rec.oobSaved == 0 && rec.witchCleanKills == 0) continue;
        PrintLine(client, " %-22s | %-6s | %4d | %4d | %6d | %4d | %4d | %6d | %4d",
            rec.name, IsStatKeyOnline(rec.key) ? "在线" : "已退出",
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
