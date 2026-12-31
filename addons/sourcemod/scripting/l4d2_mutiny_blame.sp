#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <l4d2_mutiny>

public Plugin myinfo =
{
    name        = "Left4Mutiny - Wipe Blame Ceremony",
    author      = "早八时睡觉的你",
    description = "团灭甩锅大会：团灭时自动评选本局头号背锅侠、最强内鬼、友军刺客、惹事精与孤勇大善人，支持 !mblame 随时查榜或向队友甩锅",
    version     = L4D2_MUTINY_VERSION,
    url         = "https://github.com/PureAmaya/Left4Mutiny"
};

#define SOUND_BLAME "ui/pickup_secret01.wav"

enum struct BlameStatRecord
{
    char key[64];
    char name[64];
    int  incaps;
    int  deaths;
    int  ffDealt;
    int  teamKills;
    int  witchStartles;
    int  carAlarms;
    int  mutinyDmg;
    int  mutinyIncaps;
    int  mutinyKills;
    int  revives;
    int  healsOther;
}

enum BlameIntField
{
    BlameField_MutinyDmg = 0,
    BlameField_FFDealt
};

ConVar g_cvEnable;
ConVar g_cvOnWipe;
ConVar g_cvDelay;
ConVar g_cvSound;
ConVar g_cvCountBots;
ConVar g_cvCmdCooldown;

// Configurable blame score weights
ConVar g_cvWIncap;
ConVar g_cvWDeath;
ConVar g_cvWFF;
ConVar g_cvWTK;
ConVar g_cvWWitch;
ConVar g_cvWAlarm;
ConVar g_cvWMutinyDmg;
ConVar g_cvWRevive;
ConVar g_cvWHeal;

// Per-round blame metrics keyed by Steam AccountID / SteamID
ArrayList g_hBlameList = null;
StringMap g_hBlameMap  = null;
StringMap g_hWitchHarasserMap = null;
float g_fNextBlameCmd[MAXPLAYERS + 1];

bool  g_bWipeReportShown = false;

public void OnPluginStart()
{
    LoadTranslations("common.phrases");
    LoadTranslations("l4d2_mutiny.phrases");

    g_hBlameList = new ArrayList(sizeof(BlameStatRecord));
    g_hBlameMap  = new StringMap();
    g_hWitchHarasserMap = new StringMap();

    g_cvEnable      = CreateConVar("l4d2_mutiny_blame_enable", "1", "是否启用团灭甩锅大会模块 (!mblame)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvOnWipe      = CreateConVar("l4d2_mutiny_blame_on_wipe", "1", "团灭(mission_lost)时是否自动召开甩锅大会 (0=仅手动 !mblame, 1=团灭自动播报)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvDelay       = CreateConVar("l4d2_mutiny_blame_delay", "1.0", "团灭后延迟多少秒播报甩锅大会结果 (0.0~5.0，默认1.0)", FCVAR_NOTIFY, true, 0.0, true, 5.0);
    g_cvSound       = CreateConVar("l4d2_mutiny_blame_sound", "0", "甩锅大会播报时是否播放提示音效 (0=静音[默认], 1=播放)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvCountBots   = CreateConVar("l4d2_mutiny_blame_count_bots", "0", "是否把 AI 队友也纳入背锅评选 (0=仅真人玩家, 1=包含 AI)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvCmdCooldown = CreateConVar("l4d2_mutiny_blame_cmd_cooldown", "15.0", "玩家输入 !mblame <队友> 手动向队友甩锅的冷却秒数", FCVAR_NOTIFY, true, 0.0, true, 120.0);

    g_cvWIncap      = CreateConVar("l4d2_mutiny_blame_w_incap", "15.0", "锅值权重：每次倒地增加的锅值", FCVAR_NOTIFY, true, 0.0, true, 200.0);
    g_cvWDeath      = CreateConVar("l4d2_mutiny_blame_w_death", "25.0", "锅值权重：每次阵亡增加的锅值", FCVAR_NOTIFY, true, 0.0, true, 200.0);
    g_cvWFF         = CreateConVar("l4d2_mutiny_blame_w_ff", "0.8", "锅值权重：每点友伤(黑枪)增加的锅值", FCVAR_NOTIFY, true, 0.0, true, 20.0);
    g_cvWTK         = CreateConVar("l4d2_mutiny_blame_w_tk", "60.0", "锅值权重：每次黑死队友增加的锅值", FCVAR_NOTIFY, true, 0.0, true, 300.0);
    g_cvWWitch      = CreateConVar("l4d2_mutiny_blame_w_witch", "35.0", "锅值权重：惊扰 Witch 并导致生还者受伤时增加的锅值", FCVAR_NOTIFY, true, 0.0, true, 200.0);
    g_cvWAlarm      = CreateConVar("l4d2_mutiny_blame_w_alarm", "30.0", "锅值权重：每次触发警报车增加的锅值", FCVAR_NOTIFY, true, 0.0, true, 200.0);
    g_cvWMutinyDmg  = CreateConVar("l4d2_mutiny_blame_w_mutiny_dmg", "0.6", "锅值权重：每点反水特感输出增加的锅值", FCVAR_NOTIFY, true, 0.0, true, 20.0);
    g_cvWRevive     = CreateConVar("l4d2_mutiny_blame_w_revive", "10.0", "免锅加分：每次扶起队友扣除的锅值", FCVAR_NOTIFY, true, 0.0, true, 100.0);
    g_cvWHeal       = CreateConVar("l4d2_mutiny_blame_w_heal", "12.0", "免锅加分：每次给队友打医疗包扣除的锅值", FCVAR_NOTIFY, true, 0.0, true, 100.0);

    AutoExecConfig(true, "l4d2_mutiny_blame");

    RegConsoleCmd("sm_mblame", Cmd_Blame, "查看本局甩锅榜单，或向指定队友甩锅");

    HookEvent("round_start",          Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("map_transition",       Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("mission_lost",         Event_MissionLost, EventHookMode_PostNoCopy);
    HookEvent("player_hurt",          Event_PlayerHurt);
    HookEvent("player_incapacitated", Event_PlayerIncap);
    HookEvent("player_death",         Event_PlayerDeath);
    HookEvent("revive_success",       Event_ReviveSuccess);
    HookEvent("heal_success",         Event_HealSuccess);
    HookEvent("witch_harasser_set",   Event_WitchStartled);
    HookEvent("witch_killed",         Event_WitchKilled);
    HookEvent("triggered_car_alarm",  Event_CarAlarm);
}

public void OnMapStart()
{
    PrecacheSound(SOUND_BLAME, true);
    g_bWipeReportShown = false;
}

public void OnClientPutInServer(int client)
{
    if (Mutiny_IsValidHuman(client))
    {
        GetOrCreateBlameIndex(client, false);
    }
    g_fNextBlameCmd[client] = 0.0;
}

public void OnClientAuthorized(int client, const char[] auth)
{
    if (Mutiny_IsValidHuman(client))
    {
        GetOrCreateBlameIndex(client, false);
    }
}

public void OnClientDisconnect(int client)
{
    g_fNextBlameCmd[client] = 0.0;
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    g_bWipeReportShown = false;
    ResetAllStats();
}

public void Event_MissionLost(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue || !g_cvOnWipe.BoolValue || g_bWipeReportShown)
    {
        return;
    }
    if (LibraryExists("l4d2_mutiny_core") && !Mutiny_IsEnabled())
    {
        return;
    }
    g_bWipeReportShown = true;

    float delay = g_cvDelay.FloatValue;
    if (delay <= 0.05)
    {
        BroadcastBlameCeremony("Blame_Title_Wipe");
    }
    else
    {
        CreateTimer(delay, Timer_ShowWipeBlame, _, TIMER_FLAG_NO_MAPCHANGE);
    }
}

public Action Timer_ShowWipeBlame(Handle timer)
{
    BroadcastBlameCeremony("Blame_Title_Wipe");
    return Plugin_Stop;
}

// ============================================================================
// Persistent SteamID-Keyed Stats Helpers
// ============================================================================
bool GetBlamePlayerKey(int client, char[] key, int maxlen)
{
    if (!Mutiny_IsValidClient(client))
    {
        return false;
    }
    if (IsFakeClient(client))
    {
        char botName[64];
        GetClientName(client, botName, sizeof(botName));
        FormatEx(key, maxlen, "bot:%s", botName);
        return true;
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

int GetOrCreateBlameIndex(int client, bool createIfMissing = true)
{
    char key[64];
    if (!GetBlamePlayerKey(client, key, sizeof(key)))
    {
        return -1;
    }

    int idx = -1;
    if (g_hBlameMap.GetValue(key, idx) && idx >= 0 && idx < g_hBlameList.Length)
    {
        BlameStatRecord rec;
        g_hBlameList.GetArray(idx, rec);
        GetClientName(client, rec.name, sizeof(rec.name));
        g_hBlameList.SetArray(idx, rec);
        return idx;
    }

    if (!createIfMissing)
    {
        return -1;
    }

    BlameStatRecord rec;
    strcopy(rec.key, sizeof(rec.key), key);
    GetClientName(client, rec.name, sizeof(rec.name));
    idx = g_hBlameList.PushArray(rec);
    g_hBlameMap.SetValue(key, idx);
    return idx;
}

bool IsBlameKeyOnline(const char[] key)
{
    char curKey[64];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidClient(i)) continue;
        if (GetBlamePlayerKey(i, curKey, sizeof(curKey)) && StrEqual(curKey, key))
        {
            return true;
        }
    }
    return false;
}

void FormatBlameDisplayName(int langClient, const char[] key, const char[] name, char[] out, int maxlen)
{
    if (IsBlameKeyOnline(key))
    {
        strcopy(out, maxlen, name);
    }
    else
    {
        FormatEx(out, maxlen, "%T", "Status_NameLeft", langClient, name);
    }
}

// ============================================================================
// Event Tracking
// ============================================================================
bool IsTrackablePlayer(int client)
{
    if (!Mutiny_IsValidClient(client)) return false;
    if (!g_cvCountBots.BoolValue && IsFakeClient(client)) return false;
    return true;
}

public void Event_PlayerHurt(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;

    int victim   = GetClientOfUserId(event.GetInt("userid"));
    CheckWitchDealtDamage(victim, event.GetInt("attackerentid"));

    int attacker = GetClientOfUserId(event.GetInt("attacker"));
    int dmg      = event.GetInt("dmg_health");
    if (dmg <= 0 || !Mutiny_IsValidClient(victim) || !IsTrackablePlayer(attacker) || attacker == victim)
    {
        return;
    }

    if (GetClientTeam(victim) == MUTINY_TEAM_SURVIVOR)
    {
        if (GetClientTeam(attacker) == MUTINY_TEAM_SURVIVOR)
        {
            int idx = GetOrCreateBlameIndex(attacker, true);
            if (idx != -1)
            {
                BlameStatRecord rec;
                g_hBlameList.GetArray(idx, rec);
                rec.ffDealt += dmg;
                g_hBlameList.SetArray(idx, rec);
            }
        }
        else if (GetClientTeam(attacker) == MUTINY_TEAM_INFECTED && !IsFakeClient(attacker)
            && LibraryExists("l4d2_mutiny_core") && Mutiny_IsMutinied(attacker))
        {
            int idx = GetOrCreateBlameIndex(attacker, true);
            if (idx != -1)
            {
                BlameStatRecord rec;
                g_hBlameList.GetArray(idx, rec);
                rec.mutinyDmg += dmg;
                g_hBlameList.SetArray(idx, rec);
            }
        }
    }
}

public void Event_PlayerIncap(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;

    int victim   = GetClientOfUserId(event.GetInt("userid"));
    CheckWitchDealtDamage(victim, event.GetInt("attackerentid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));

    if (IsTrackablePlayer(victim) && GetClientTeam(victim) == MUTINY_TEAM_SURVIVOR)
    {
        int idx = GetOrCreateBlameIndex(victim, true);
        if (idx != -1)
        {
            BlameStatRecord rec;
            g_hBlameList.GetArray(idx, rec);
            rec.incaps++;
            g_hBlameList.SetArray(idx, rec);
        }
    }

    if (IsTrackablePlayer(attacker) && attacker != victim && GetClientTeam(attacker) == MUTINY_TEAM_INFECTED
        && !IsFakeClient(attacker) && LibraryExists("l4d2_mutiny_core") && Mutiny_IsMutinied(attacker))
    {
        int idx = GetOrCreateBlameIndex(attacker, true);
        if (idx != -1)
        {
            BlameStatRecord rec;
            g_hBlameList.GetArray(idx, rec);
            rec.mutinyIncaps++;
            g_hBlameList.SetArray(idx, rec);
        }
    }
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;

    int victim   = GetClientOfUserId(event.GetInt("userid"));
    CheckWitchDealtDamage(victim, event.GetInt("attackerentid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));

    if (IsTrackablePlayer(victim) && GetClientTeam(victim) == MUTINY_TEAM_SURVIVOR)
    {
        int idx = GetOrCreateBlameIndex(victim, true);
        if (idx != -1)
        {
            BlameStatRecord rec;
            g_hBlameList.GetArray(idx, rec);
            rec.deaths++;
            g_hBlameList.SetArray(idx, rec);
        }
    }

    if (IsTrackablePlayer(attacker) && attacker != victim && Mutiny_IsValidClient(victim) && GetClientTeam(victim) == MUTINY_TEAM_SURVIVOR)
    {
        if (GetClientTeam(attacker) == MUTINY_TEAM_SURVIVOR)
        {
            int idx = GetOrCreateBlameIndex(attacker, true);
            if (idx != -1)
            {
                BlameStatRecord rec;
                g_hBlameList.GetArray(idx, rec);
                rec.teamKills++;
                g_hBlameList.SetArray(idx, rec);
            }
        }
        else if (GetClientTeam(attacker) == MUTINY_TEAM_INFECTED && !IsFakeClient(attacker)
            && LibraryExists("l4d2_mutiny_core") && Mutiny_IsMutinied(attacker))
        {
            int idx = GetOrCreateBlameIndex(attacker, true);
            if (idx != -1)
            {
                BlameStatRecord rec;
                g_hBlameList.GetArray(idx, rec);
                rec.mutinyKills++;
                g_hBlameList.SetArray(idx, rec);
            }
        }
    }
}

public void Event_ReviveSuccess(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;
    int savior  = GetClientOfUserId(event.GetInt("userid"));
    int subject = GetClientOfUserId(event.GetInt("subject"));
    if (IsTrackablePlayer(savior) && savior != subject && GetClientTeam(savior) == MUTINY_TEAM_SURVIVOR)
    {
        int idx = GetOrCreateBlameIndex(savior, true);
        if (idx != -1)
        {
            BlameStatRecord rec;
            g_hBlameList.GetArray(idx, rec);
            rec.revives++;
            g_hBlameList.SetArray(idx, rec);
        }
    }
}

public void Event_HealSuccess(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;
    int healer  = GetClientOfUserId(event.GetInt("userid"));
    int subject = GetClientOfUserId(event.GetInt("subject"));
    if (IsTrackablePlayer(healer) && healer != subject && GetClientTeam(healer) == MUTINY_TEAM_SURVIVOR)
    {
        int idx = GetOrCreateBlameIndex(healer, true);
        if (idx != -1)
        {
            BlameStatRecord rec;
            g_hBlameList.GetArray(idx, rec);
            rec.healsOther++;
            g_hBlameList.SetArray(idx, rec);
        }
    }
}

public void Event_WitchStartled(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;
    int client = GetClientOfUserId(event.GetInt("userid"));
    int witchEnt = event.GetInt("witchid");
    if (IsTrackablePlayer(client) && GetClientTeam(client) == MUTINY_TEAM_SURVIVOR && witchEnt > MaxClients && IsValidEntity(witchEnt))
    {
        int idx = GetOrCreateBlameIndex(client, true);
        if (idx != -1)
        {
            char witchKey[24];
            FormatEx(witchKey, sizeof(witchKey), "%d", EntIndexToEntRef(witchEnt));
            g_hWitchHarasserMap.SetValue(witchKey, idx);
        }
    }
}

public void Event_WitchKilled(Event event, const char[] name, bool dontBroadcast)
{
    int witchEnt = event.GetInt("witchid");
    if (witchEnt > MaxClients && IsValidEntity(witchEnt))
    {
        char witchKey[24];
        FormatEx(witchKey, sizeof(witchKey), "%d", EntIndexToEntRef(witchEnt));
        g_hWitchHarasserMap.Remove(witchKey);
    }
}

void CheckWitchDealtDamage(int victim, int attackerEnt)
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

    int harasserIdx = -1;
    if (g_hWitchHarasserMap.GetValue(witchKey, harasserIdx))
    {
        g_hWitchHarasserMap.Remove(witchKey);
        if (harasserIdx >= 0 && harasserIdx < g_hBlameList.Length)
        {
            BlameStatRecord rec;
            g_hBlameList.GetArray(harasserIdx, rec);
            rec.witchStartles++;
            g_hBlameList.SetArray(harasserIdx, rec);
        }
    }
}

public void Event_CarAlarm(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (IsTrackablePlayer(client) && GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        int idx = GetOrCreateBlameIndex(client, true);
        if (idx != -1)
        {
            BlameStatRecord rec;
            g_hBlameList.GetArray(idx, rec);
            rec.carAlarms++;
            g_hBlameList.SetArray(idx, rec);
        }
    }
}

// ============================================================================
// Command: !blame [target]
// ============================================================================
public Action Cmd_Blame(int client, int args)
{
    if (!g_cvEnable.BoolValue)
    {
        if (client > 0) Mutiny_PrintToChatTag(client, "%t", "Blame_Disabled");
        return Plugin_Handled;
    }

    if (client == 0 || GetCmdReplySource() == SM_REPLY_TO_CONSOLE)
    {
        PrintBlameTableToConsole(client, "Blame_Title_Table");
        return Plugin_Handled;
    }
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;

    // Optional target argument: playfully toss a blame pot at a teammate
    if (args >= 1)
    {
        float cd = g_fNextBlameCmd[client] - GetGameTime();
        if (cd > 0.0)
        {
            Mutiny_PrintToChatTag(client, "%t", "Blame_Cooldown", RoundToCeil(cd));
            return Plugin_Handled;
        }

        char arg[64];
        GetCmdArg(1, arg, sizeof(arg));
        int target = FindTarget(client, arg, false, false);
        if (target <= 0)
        {
            return Plugin_Handled;
        }

        g_fNextBlameCmd[client] = GetGameTime() + g_cvCmdCooldown.FloatValue;
        int tIdx = GetOrCreateBlameIndex(target, false);
        float score = 0.0;
        if (tIdx != -1)
        {
            BlameStatRecord rec;
            g_hBlameList.GetArray(tIdx, rec);
            score = CalcBlameScore(rec);
        }
        if (target == client)
        {
            Mutiny_PrintToChatAll("%t", "Blame_TossSelf", client, RoundToNearest(score));
        }
        else
        {
            Mutiny_PrintToChatAll("%t", "Blame_TossOther", client, target, target, RoundToNearest(score));
        }
        return Plugin_Handled;
    }

    if (!HasAnyActivity())
    {
        Mutiny_PrintToChatTag(client, "%t", "Blame_NoActivity");
        return Plugin_Handled;
    }

    PrintBlameSummaryToClient(client, "Blame_Title_Current");
    PrintBlameTableToConsole(client, "Blame_Title_Table");
    Mutiny_PrintToChatTag(client, "%t", "Blame_ConsoleHint");
    return Plugin_Handled;
}

// ============================================================================
// Ceremony Broadcast & Console Table
// ============================================================================
float CalcBlameScore(const BlameStatRecord rec)
{
    float score = 0.0;
    score += float(rec.incaps) * g_cvWIncap.FloatValue;
    score += float(rec.deaths) * g_cvWDeath.FloatValue;
    score += float(rec.ffDealt) * g_cvWFF.FloatValue;
    score += float(rec.teamKills) * g_cvWTK.FloatValue;
    score += float(rec.witchStartles) * g_cvWWitch.FloatValue;
    score += float(rec.carAlarms) * g_cvWAlarm.FloatValue;
    score += float(rec.mutinyDmg) * g_cvWMutinyDmg.FloatValue;
    score += float(rec.mutinyIncaps) * 25.0;
    score += float(rec.mutinyKills) * 45.0;
    score -= float(rec.revives) * g_cvWRevive.FloatValue;
    score -= float(rec.healsOther) * g_cvWHeal.FloatValue;
    if (score < 0.0) score = 0.0;
    return score;
}

void BroadcastBlameCeremony(const char[] titlePhrase)
{
    if (!HasAnyActivity())
    {
        return;
    }

    int topBlame    = FindTopBlamePlayer();
    int topTraitor  = FindTopIntPlayer(BlameField_MutinyDmg);
    int topFF       = FindTopIntPlayer(BlameField_FFDealt);
    int topTrouble  = FindTopTroublemaker();
    int topSaint    = FindTopSaint();

    BlameStatRecord rec;
    char dispName[80], title[96], reason[128], tkSuffix[32];

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;

        FormatEx(title, sizeof(title), "%T", titlePhrase, i);
        Mutiny_PrintToChat(i, "{green}================ %s ================{default}", title);
        if (topBlame != -1)
        {
            g_hBlameList.GetArray(topBlame, rec);
            FormatBlameDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            FormatBlameHighlights(i, rec, reason, sizeof(reason));
            Mutiny_PrintToChat(i, "%t", "Blame_Award_Top", dispName, RoundToNearest(CalcBlameScore(rec)), reason);
        }
        if (topTraitor != -1)
        {
            g_hBlameList.GetArray(topTraitor, rec);
            FormatBlameDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Blame_Award_Traitor", dispName, rec.mutinyDmg, rec.mutinyIncaps);
        }
        if (topFF != -1)
        {
            g_hBlameList.GetArray(topFF, rec);
            FormatBlameDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            if (rec.teamKills > 0) FormatEx(tkSuffix, sizeof(tkSuffix), "%T", "Blame_Award_FFWithTK", i);
            else tkSuffix[0] = '\0';
            Mutiny_PrintToChat(i, "%t", "Blame_Award_FF", dispName, rec.ffDealt, tkSuffix);
        }
        if (topTrouble != -1)
        {
            g_hBlameList.GetArray(topTrouble, rec);
            FormatBlameDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Blame_Award_Trouble", dispName, rec.witchStartles, rec.carAlarms);
        }
        if (topSaint != -1 && topSaint != topBlame)
        {
            g_hBlameList.GetArray(topSaint, rec);
            FormatBlameDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            Mutiny_PrintToChat(i, "%t", "Blame_Award_Saint", dispName, rec.revives, rec.healsOther);
        }
        Mutiny_PrintToChat(i, "{green}===================================================={default}");

        PrintBlameTableToConsole(i, titlePhrase);
        if (g_cvSound.BoolValue)
        {
            EmitSoundToClient(i, SOUND_BLAME);
        }
    }
}

void PrintBlameSummaryToClient(int client, const char[] titlePhrase)
{
    int topBlame   = FindTopBlamePlayer();
    int topTraitor = FindTopIntPlayer(BlameField_MutinyDmg);
    int topFF      = FindTopIntPlayer(BlameField_FFDealt);
    int topTrouble = FindTopTroublemaker();
    int topSaint   = FindTopSaint();

    BlameStatRecord rec;
    char dispName[80], title[96];
    FormatEx(title, sizeof(title), "%T", titlePhrase, client);
    Mutiny_PrintToChat(client, "{green}=== %s ==={default}", title);
    if (topBlame != -1)
    {
        g_hBlameList.GetArray(topBlame, rec);
        FormatBlameDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Blame_Short_Top", dispName, RoundToNearest(CalcBlameScore(rec)));
    }
    if (topTraitor != -1)
    {
        g_hBlameList.GetArray(topTraitor, rec);
        FormatBlameDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Blame_Short_Traitor", dispName, rec.mutinyDmg, rec.mutinyIncaps);
    }
    if (topFF != -1)
    {
        g_hBlameList.GetArray(topFF, rec);
        FormatBlameDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Blame_Short_FF", dispName, rec.ffDealt);
    }
    if (topTrouble != -1)
    {
        g_hBlameList.GetArray(topTrouble, rec);
        FormatBlameDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Blame_Short_Trouble", dispName, rec.witchStartles, rec.carAlarms);
    }
    if (topSaint != -1 && topSaint != topBlame)
    {
        g_hBlameList.GetArray(topSaint, rec);
        FormatBlameDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        Mutiny_PrintToChat(client, "%t", "Blame_Short_Saint", dispName, rec.revives, rec.healsOther);
    }

    int myIdx = GetOrCreateBlameIndex(client, false);
    if (myIdx != -1)
    {
        g_hBlameList.GetArray(myIdx, rec);
        Mutiny_PrintToChat(client, "%t", "Blame_SelfScore",
            RoundToNearest(CalcBlameScore(rec)), rec.incaps, rec.deaths, rec.ffDealt, rec.revives);
    }
    else
    {
        Mutiny_PrintToChat(client, "%t", "Blame_SelfScore", 0, 0, 0, 0, 0);
    }
}

void PrintBlameTableToConsole(int client, const char[] titlePhrase)
{
    int lang = (client > 0) ? client : LANG_SERVER;
    char title[96], header[128], stOnline[24], stLeft[24];
    FormatEx(title, sizeof(title), "%T", titlePhrase, lang);
    FormatEx(header, sizeof(header), "%T", "Blame_Console_Header", lang);
    FormatEx(stOnline, sizeof(stOnline), "%T", "Status_Online", lang);
    FormatEx(stLeft, sizeof(stLeft), "%T", "Status_Left", lang);

    PrintLine(client, "========================================================================================");
    PrintLine(client, " %s", title);
    PrintLine(client, " %s", header);
    PrintLine(client, "----------------------------------------------------------------------------------------");
    int len = g_hBlameList.Length;
    BlameStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hBlameList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        if (!HasPlayerActivity(rec)) continue;
        PrintLine(client, " %-22s | %-6s | %4.0f | %4d | %4d | %4d | %4d | %6d | %2d/%-2d",
            rec.name, IsBlameKeyOnline(rec.key) ? stOnline : stLeft,
            CalcBlameScore(rec), rec.incaps, rec.deaths, rec.ffDealt,
            rec.witchStartles + rec.carAlarms, rec.mutinyDmg, rec.revives, rec.healsOther);
    }
    PrintLine(client, "========================================================================================");
}

void PrintLine(int client, const char[] fmt, any ...)
{
    char buf[256];
    VFormat(buf, sizeof(buf), fmt, 3);
    if (client == 0) ReplyToCommand(client, "%s", buf);
    else PrintToConsole(client, "%s", buf);
}

void FormatBlameHighlights(int langClient, const BlameStatRecord rec, char[] buf, int maxlen)
{
    buf[0] = '\0';
    char part[48];
    if (rec.incaps > 0)
    {
        FormatEx(part, sizeof(part), "%T ", "Blame_HL_Incap", langClient, rec.incaps);
        StrCat(buf, maxlen, part);
    }
    if (rec.deaths > 0)
    {
        FormatEx(part, sizeof(part), "%T ", "Blame_HL_Death", langClient, rec.deaths);
        StrCat(buf, maxlen, part);
    }
    if (rec.ffDealt > 0)
    {
        FormatEx(part, sizeof(part), "%T ", "Blame_HL_FF", langClient, rec.ffDealt);
        StrCat(buf, maxlen, part);
    }
    if (rec.witchStartles > 0)
    {
        FormatEx(part, sizeof(part), "%T ", "Blame_HL_Witch", langClient, rec.witchStartles);
        StrCat(buf, maxlen, part);
    }
    if (rec.carAlarms > 0)
    {
        FormatEx(part, sizeof(part), "%T ", "Blame_HL_Alarm", langClient, rec.carAlarms);
        StrCat(buf, maxlen, part);
    }
    if (rec.mutinyDmg > 0)
    {
        FormatEx(part, sizeof(part), "%T ", "Blame_HL_Mutiny", langClient, rec.mutinyDmg);
        StrCat(buf, maxlen, part);
    }
    if (buf[0] == '\0')
    {
        FormatEx(buf, maxlen, "%T", "Blame_HL_None", langClient);
    }
    else
    {
        TrimString(buf);
    }
}

// ============================================================================
// Helpers
// ============================================================================
int FindTopBlamePlayer()
{
    int best = -1;
    float bestScore = 0.0;
    int len = g_hBlameList.Length;
    BlameStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hBlameList.GetArray(i, rec);
        if (rec.name[0] == '\0' || !HasPlayerActivity(rec)) continue;
        float s = CalcBlameScore(rec);
        if (s > bestScore)
        {
            bestScore = s;
            best = i;
        }
    }
    return best;
}

int FindTopIntPlayer(BlameIntField field)
{
    int best = -1;
    int bestVal = 0;
    int len = g_hBlameList.Length;
    BlameStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hBlameList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        int val = (field == BlameField_MutinyDmg) ? rec.mutinyDmg : rec.ffDealt;
        if (val > bestVal)
        {
            bestVal = val;
            best = i;
        }
    }
    return best;
}

int FindTopTroublemaker()
{
    int best = -1;
    int bestVal = 0;
    int len = g_hBlameList.Length;
    BlameStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hBlameList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        int v = rec.witchStartles + rec.carAlarms;
        if (v > bestVal)
        {
            bestVal = v;
            best = i;
        }
    }
    return best;
}

int FindTopSaint()
{
    int best = -1;
    int bestVal = 0;
    int len = g_hBlameList.Length;
    BlameStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hBlameList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        int v = rec.revives + rec.healsOther * 2;
        if (v > bestVal)
        {
            bestVal = v;
            best = i;
        }
    }
    return best;
}

bool HasPlayerActivity(const BlameStatRecord rec)
{
    return (rec.incaps > 0 || rec.deaths > 0 || rec.ffDealt > 0 || rec.teamKills > 0
        || rec.witchStartles > 0 || rec.carAlarms > 0 || rec.mutinyDmg > 0
        || rec.revives > 0 || rec.healsOther > 0);
}

bool HasAnyActivity()
{
    int len = g_hBlameList.Length;
    BlameStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hBlameList.GetArray(i, rec);
        if (rec.name[0] != '\0' && HasPlayerActivity(rec))
        {
            return true;
        }
    }
    return false;
}

void ResetAllStats()
{
    g_hBlameList.Clear();
    g_hBlameMap.Clear();
    g_hWitchHarasserMap.Clear();
}
