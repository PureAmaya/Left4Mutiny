#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <l4d2_mutiny>

public Plugin myinfo =
{
    name        = "Left4Mutiny - Friendly Fire Reporter & Stats",
    author      = "早八时睡觉的你",
    description = "黑枪实时播报与战绩汇总：聊天框播报武器、部位与伤害，支持过关与结局汇总及 !mffstats",
    version     = L4D2_MUTINY_VERSION,
    url         = "https://github.com/PureAmaya/Left4Mutiny"
};

enum struct FFStatRecord
{
    char key[64];
    char name[64];
    // Campaign-wide totals
    int  dealt;
    int  dealtHits;
    int  headshots;
    int  taken;
    int  takenHits;
    int  teamKills;
    // Per-chapter totals
    int  chapDealt;
    int  chapDealtHits;
    int  chapHeadshots;
    int  chapTaken;
    int  chapTakenHits;
    int  chapTeamKills;
}

enum FFStatField
{
    FFField_Dealt = 0,
    FFField_Taken,
    FFField_Headshots,
    FFField_TeamKills
};

ConVar g_cvEnable;
ConVar g_cvAnnounce;
ConVar g_cvAnnounceTarget;
ConVar g_cvMinDmg;
ConVar g_cvMergeWindow;
ConVar g_cvShowHitgroup;
ConVar g_cvCountBotAttacker;
ConVar g_cvCountBotVictim;
ConVar g_cvCountFire;
ConVar g_cvCountBlast;
ConVar g_cvSummaryMode;
ConVar g_cvChapterReset;
ConVar g_cvRevengeEnable;
ConVar g_cvRevengeThreshold;
ConVar g_cvRevengeCooldown;
ConVar g_cvRevengeDuration;
ConVar g_cvRevengeMaxSpawns;

// Campaign-wide & per-chapter FF statistics keyed by Steam AccountID / SteamID
ArrayList g_hFFList = null;
StringMap g_hFFMap  = null;

// Friendly-fire counter-mutiny invite state per victim
int    g_iFFRevengeAccum[MAXPLAYERS + 1];
float  g_fFFRevengeNextTime[MAXPLAYERS + 1];
bool   g_bFFRevengePromptOpen[MAXPLAYERS + 1];

// Short-window aggregation per (attacker, victim) pair to prevent shotgun/fire spam
int    g_iPendingDmg[MAXPLAYERS + 1][MAXPLAYERS + 1];
int    g_iPendingHitgroup[MAXPLAYERS + 1][MAXPLAYERS + 1];
int    g_iPendingDmgType[MAXPLAYERS + 1][MAXPLAYERS + 1];
char   g_sPendingWeapon[MAXPLAYERS + 1][MAXPLAYERS + 1][48];
Handle g_hPendingTimer[MAXPLAYERS + 1][MAXPLAYERS + 1];

bool   g_bFinaleSummaryShown = false;

public void OnPluginStart()
{
    LoadTranslations("l4d2_mutiny.phrases");

    g_hFFList = new ArrayList(sizeof(FFStatRecord));
    g_hFFMap  = new StringMap();

    g_cvEnable           = CreateConVar("l4d2_mutiny_ff_enable", "1", "是否启用黑枪(友伤)播报与统计模块 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvAnnounce         = CreateConVar("l4d2_mutiny_ff_announce", "1", "是否在聊天框实时播报每一次黑枪 (0=仅记录统计不实时刷屏, 1=开启实时播报)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvAnnounceTarget   = CreateConVar("l4d2_mutiny_ff_announce_target", "0", "黑枪实时播报对象 (0=全游戏所有玩家可见[默认], 1=仅开黑枪者和被打者可见)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvMinDmg           = CreateConVar("l4d2_mutiny_ff_min_dmg", "2.0", "触发聊天框实时播报的最低单次(合并后)友伤阈值 (0.0~100.0，默认2.0)", FCVAR_NOTIFY, true, 0.0, true, 100.0);
    g_cvMergeWindow      = CreateConVar("l4d2_mutiny_ff_merge_window", "0.80", "同一攻击者对同一队友的伤害合并窗口秒数(防连发/霰弹枪/燃烧瓶刷屏, 0.0=不合并, 默认0.80秒)", FCVAR_NOTIFY, true, 0.0, true, 3.0);
    g_cvShowHitgroup     = CreateConVar("l4d2_mutiny_ff_show_hitgroup", "1", "实时播报时是否显示命中部位(头部/胸部/腹部/四肢等, 0=不显示, 1=显示)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvCountBotAttacker = CreateConVar("l4d2_mutiny_ff_count_bot_attacker", "0", "是否播报/统计 AI 队友造成的友伤 (0=仅真人黑枪, 1=包含 AI 队友)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvCountBotVictim   = CreateConVar("l4d2_mutiny_ff_count_bot_victim", "0", "是否播报/统计打在 AI 队友身上的友伤 (0=仅统计打真人队友[默认], 1=包含打 AI 队友)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvCountFire        = CreateConVar("l4d2_mutiny_ff_count_fire", "1", "是否播报/统计火焰/燃烧瓶友伤 (0=忽略火焰, 1=计入火焰)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvCountBlast       = CreateConVar("l4d2_mutiny_ff_count_blast", "1", "是否播报/统计爆炸物友伤 (0=忽略爆炸, 1=计入爆炸)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvSummaryMode      = CreateConVar("l4d2_mutiny_ff_summary_mode", "2", "黑枪汇总报告模式 (0=关闭自动汇总, 1=仅整章战役救援通关汇总, 2=每一小关过关及救援结局都汇总[默认])", FCVAR_NOTIFY, true, 0.0, true, 2.0);
    g_cvChapterReset     = CreateConVar("l4d2_mutiny_ff_chapter_reset", "1", "当 summary_mode=2 时，每小关播报内容 (0=跨关累计整章, 1=每小关单独统计且救援结局仍展示整章总汇总[默认])", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvRevengeEnable    = CreateConVar("l4d2_mutiny_ff_revenge_enable", "1", "是否启用被队友黑枪累计超阈值时的反击变身邀请 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvRevengeThreshold = CreateConVar("l4d2_mutiny_ff_revenge_threshold", "50", "本局累计承受队友友伤达到多少点时触发一次反击变身邀请 (10~500，默认50)", FCVAR_NOTIFY, true, 10.0, true, 500.0);
    g_cvRevengeCooldown  = CreateConVar("l4d2_mutiny_ff_revenge_cooldown", "180.0", "同一玩家两次触发黑枪反击邀请的最小间隔秒数 (0~600，默认180)", FCVAR_NOTIFY, true, 0.0, true, 600.0);
    g_cvRevengeDuration  = CreateConVar("l4d2_mutiny_ff_revenge_duration", "0.0", "黑枪反击变身的最长持续秒数 (0=使用Core默认值)", FCVAR_NOTIFY, true, 0.0, true, 600.0);
    g_cvRevengeMaxSpawns = CreateConVar("l4d2_mutiny_ff_revenge_max_spawns", "0", "黑枪反击变身的最大特感阵亡次数 (0=使用Core默认值)", FCVAR_NOTIFY, true, 0.0, true, 20.0);

    AutoExecConfig(true, "l4d2_mutiny_ffking");

    RegConsoleCmd("sm_mffstats", Cmd_ShowFFStats, "查看黑枪战绩排行");
    RegConsoleCmd("sm_mffrank",  Cmd_ShowFFStats, "查看黑枪战绩排行");

    HookEvent("player_hurt",            Event_PlayerHurt);
    HookEvent("player_death",           Event_PlayerDeath);
    HookEvent("round_start",            Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("map_transition",         Event_MapTransition, EventHookMode_PostNoCopy);
    HookEvent("finale_win",             Event_FinaleWin, EventHookMode_PostNoCopy);
    HookEvent("finale_vehicle_leaving", Event_FinaleWin, EventHookMode_PostNoCopy);
}

public void OnPluginEnd()
{
    ClearAllPendingTimers();
}

public void OnMapStart()
{
    g_bFinaleSummaryShown = false;
}

public void OnMapEnd()
{
    ClearAllPendingTimers();
}

public void OnClientPutInServer(int client)
{
    if (Mutiny_IsValidHuman(client))
    {
        GetOrCreateFFIndex(client, false);
    }
}

public void OnClientAuthorized(int client, const char[] auth)
{
    if (Mutiny_IsValidHuman(client))
    {
        GetOrCreateFFIndex(client, false);
    }
}

public void OnClientDisconnect(int client)
{
    g_iFFRevengeAccum[client] = 0;
    g_fFFRevengeNextTime[client] = 0.0;
    g_bFFRevengePromptOpen[client] = false;
    for (int i = 1; i <= MaxClients; i++)
    {
        delete g_hPendingTimer[client][i];
        delete g_hPendingTimer[i][client];
        g_iPendingDmg[client][i] = 0;
        g_iPendingDmg[i][client] = 0;
    }
}

public void Mutiny_OnEnableChanged(bool enabled)
{
    if (!enabled)
    {
        ResetFFRevengeStates();
    }
}

void ResetFFRevengeStates()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        g_iFFRevengeAccum[i] = 0;
        g_fFFRevengeNextTime[i] = 0.0;
        g_bFFRevengePromptOpen[i] = false;
    }
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    g_bFinaleSummaryShown = false;
    ClearAllPendingTimers();
    ResetFFRevengeStates();
}

public void Event_MapTransition(Event event, const char[] name, bool dontBroadcast)
{
    FlushAllPendingFF();
    if (g_cvEnable.BoolValue && g_cvSummaryMode.IntValue == 2)
    {
        if (g_cvChapterReset.BoolValue)
        {
            // Per-chapter standalone report (does NOT wipe campaign totals for finale!)
            if (HasAnyFFActivity(true))
            {
                BroadcastFFSummary("FF_Title_Chapter", true);
            }
        }
        else if (HasAnyFFActivity(false))
        {
            BroadcastFFSummary("FF_Title_Campaign", false);
        }
    }
    // Always reset per-chapter counters for the next chapter while keeping campaign totals intact
    ResetChapterFFStats();
    ResetFFRevengeStates();
}

public void Event_FinaleWin(Event event, const char[] name, bool dontBroadcast)
{
    FlushAllPendingFF();
    if (g_bFinaleSummaryShown || !g_cvEnable.BoolValue || g_cvSummaryMode.IntValue == 0)
    {
        return;
    }
    g_bFinaleSummaryShown = true;

    if (HasAnyFFActivity(false))
    {
        CreateTimer(1.6, Timer_ShowFinaleFFSummary, _, TIMER_FLAG_NO_MAPCHANGE);
    }
}

public Action Timer_ShowFinaleFFSummary(Handle timer)
{
    BroadcastFFSummary("FF_Title_Finale", false);
    ResetAllFFStats();
    return Plugin_Stop;
}

// ============================================================================
// Persistent SteamID-Keyed Stats Helpers
// ============================================================================
bool GetFFPlayerKey(int client, char[] key, int maxlen)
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

int GetOrCreateFFIndex(int client, bool createIfMissing = true)
{
    char key[64];
    if (!GetFFPlayerKey(client, key, sizeof(key)))
    {
        return -1;
    }

    int idx = -1;
    if (g_hFFMap.GetValue(key, idx) && idx >= 0 && idx < g_hFFList.Length)
    {
        FFStatRecord rec;
        g_hFFList.GetArray(idx, rec);
        GetClientName(client, rec.name, sizeof(rec.name));
        g_hFFList.SetArray(idx, rec);
        return idx;
    }

    if (!createIfMissing)
    {
        return -1;
    }

    FFStatRecord rec;
    strcopy(rec.key, sizeof(rec.key), key);
    GetClientName(client, rec.name, sizeof(rec.name));
    idx = g_hFFList.PushArray(rec);
    g_hFFMap.SetValue(key, idx);
    return idx;
}

bool IsFFKeyOnline(const char[] key)
{
    char curKey[64];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidClient(i)) continue;
        if (GetFFPlayerKey(i, curKey, sizeof(curKey)) && StrEqual(curKey, key))
        {
            return true;
        }
    }
    return false;
}

void FormatFFDisplayName(int langClient, const char[] key, const char[] name, char[] out, int maxlen)
{
    if (IsFFKeyOnline(key))
    {
        strcopy(out, maxlen, name);
    }
    else
    {
        FormatEx(out, maxlen, "%T", "Status_NameLeft", langClient, name);
    }
}

// ============================================================================
// Friendly Fire Tracking & Real-Time Chat Reporter
// ============================================================================
public void Event_PlayerHurt(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;
    if (LibraryExists("l4d2_mutiny_core") && !Mutiny_IsEnabled()) return;

    int victim   = GetClientOfUserId(event.GetInt("userid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));

    if (!Mutiny_IsValidClient(victim) || !Mutiny_IsValidClient(attacker) || victim == attacker)
    {
        return;
    }
    if (GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR || GetClientTeam(attacker) != MUTINY_TEAM_SURVIVOR)
    {
        return;
    }
    if (!g_cvCountBotAttacker.BoolValue && IsFakeClient(attacker))
    {
        return;
    }
    if (!g_cvCountBotVictim.BoolValue && IsFakeClient(victim))
    {
        return;
    }

    int dmg = event.GetInt("dmg_health");
    if (dmg <= 0) return;

    int dmgType = event.GetInt("type");
    if (!g_cvCountFire.BoolValue && ((dmgType & DMG_BURN) != 0 || (dmgType & DMG_IGNITE) != 0))
    {
        return;
    }
    if (!g_cvCountBlast.BoolValue && ((dmgType & DMG_BLAST) != 0 || (dmgType & DMG_BLAST_SURFACE) != 0))
    {
        return;
    }

    int hitgroup = event.GetInt("hitgroup");
    char rawWeapon[48];
    event.GetString("weapon", rawWeapon, sizeof(rawWeapon));

    char weaponDisplay[48];
    FormatFriendlyWeaponName(attacker, rawWeapon, dmgType, weaponDisplay, sizeof(weaponDisplay));

    // Record both campaign-wide and per-chapter stats immediately by SteamID
    int aIdx = GetOrCreateFFIndex(attacker, true);
    if (aIdx != -1)
    {
        FFStatRecord rec;
        g_hFFList.GetArray(aIdx, rec);
        rec.dealt += dmg;
        rec.dealtHits++;
        rec.chapDealt += dmg;
        rec.chapDealtHits++;
        if (hitgroup == 1)
        {
            rec.headshots++;
            rec.chapHeadshots++;
        }
        g_hFFList.SetArray(aIdx, rec);
    }

    int vIdx = GetOrCreateFFIndex(victim, true);
    if (vIdx != -1)
    {
        FFStatRecord rec;
        g_hFFList.GetArray(vIdx, rec);
        rec.taken += dmg;
        rec.takenHits++;
        rec.chapTaken += dmg;
        rec.chapTakenHits++;
        g_hFFList.SetArray(vIdx, rec);
    }

    // Check optional FF counter-mutiny invite for human victim
    TryTriggerFFRevengeInvite(victim, dmg);

    if (!g_cvAnnounce.BoolValue)
    {
        return;
    }

    float mergeWin = g_cvMergeWindow.FloatValue;
    if (mergeWin <= 0.01)
    {
        if (float(dmg) >= g_cvMinDmg.FloatValue)
        {
            PrintFFChatLine(attacker, victim, weaponDisplay, hitgroup, dmgType, dmg);
        }
        return;
    }

    // Aggregate rapid hits (shotgun pellets / fire ticks) for this (attacker, victim) pair
    g_iPendingDmg[attacker][victim] += dmg;
    g_iPendingDmgType[attacker][victim] |= dmgType;
    if (weaponDisplay[0] != '\0')
    {
        strcopy(g_sPendingWeapon[attacker][victim], sizeof(g_sPendingWeapon[][]), weaponDisplay);
    }
    // Prefer Headshot (1) > specific limb/torso (2..7) > generic (0)
    int curHg = g_iPendingHitgroup[attacker][victim];
    if (hitgroup == 1 || (curHg == 0 && hitgroup > 0))
    {
        g_iPendingHitgroup[attacker][victim] = hitgroup;
    }

    if (g_hPendingTimer[attacker][victim] == null)
    {
        DataPack dp = new DataPack();
        dp.WriteCell(GetClientUserId(attacker));
        dp.WriteCell(GetClientUserId(victim));
        dp.WriteCell(attacker);
        dp.WriteCell(victim);
        g_hPendingTimer[attacker][victim] = CreateTimer(mergeWin, Timer_FlushPendingFF, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
    }
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue) return;
    if (LibraryExists("l4d2_mutiny_core") && !Mutiny_IsEnabled()) return;

    int victim   = GetClientOfUserId(event.GetInt("userid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));
    if (!Mutiny_IsValidClient(victim) || !Mutiny_IsValidClient(attacker) || victim == attacker)
    {
        return;
    }
    if (GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR || GetClientTeam(attacker) != MUTINY_TEAM_SURVIVOR)
    {
        return;
    }
    if (!g_cvCountBotAttacker.BoolValue && IsFakeClient(attacker))
    {
        return;
    }
    if (!g_cvCountBotVictim.BoolValue && IsFakeClient(victim))
    {
        return;
    }

    int aIdx = GetOrCreateFFIndex(attacker, true);
    if (aIdx != -1)
    {
        FFStatRecord rec;
        g_hFFList.GetArray(aIdx, rec);
        rec.teamKills++;
        rec.chapTeamKills++;
        g_hFFList.SetArray(aIdx, rec);
    }

    if (g_cvAnnounce.BoolValue)
    {
        if (g_cvAnnounceTarget.IntValue == 1)
        {
            if (Mutiny_IsValidHuman(attacker))
            {
                Mutiny_PrintToChatTag(attacker, "%t", "FF_TeamKill", attacker, victim);
            }
            if (Mutiny_IsValidHuman(victim) && victim != attacker)
            {
                Mutiny_PrintToChatTag(victim, "%t", "FF_TeamKill", attacker, victim);
            }
        }
        else
        {
            Mutiny_PrintToChatAllTag("%t", "FF_TeamKill", attacker, victim);
        }
    }
}

public Action Timer_FlushPendingFF(Handle timer, DataPack dp)
{
    dp.Reset();
    int attackerUid = dp.ReadCell();
    int victimUid   = dp.ReadCell();
    int aSlot       = dp.ReadCell();
    int vSlot       = dp.ReadCell();

    if (aSlot > 0 && aSlot <= MaxClients && vSlot > 0 && vSlot <= MaxClients)
    {
        g_hPendingTimer[aSlot][vSlot] = null;
        int totalDmg = g_iPendingDmg[aSlot][vSlot];
        int hitgroup = g_iPendingHitgroup[aSlot][vSlot];
        int dmgType  = g_iPendingDmgType[aSlot][vSlot];
        char wepName[48];
        strcopy(wepName, sizeof(wepName), g_sPendingWeapon[aSlot][vSlot]);

        g_iPendingDmg[aSlot][vSlot] = 0;
        g_iPendingHitgroup[aSlot][vSlot] = 0;
        g_iPendingDmgType[aSlot][vSlot] = 0;
        g_sPendingWeapon[aSlot][vSlot][0] = '\0';

        int attacker = GetClientOfUserId(attackerUid);
        int victim   = GetClientOfUserId(victimUid);
        if (totalDmg > 0 && float(totalDmg) >= g_cvMinDmg.FloatValue && Mutiny_IsValidClient(attacker) && Mutiny_IsValidClient(victim))
        {
            PrintFFChatLine(attacker, victim, wepName, hitgroup, dmgType, totalDmg);
        }
    }
    return Plugin_Stop;
}

void PrintFFChatLineToClient(int receiver, int attacker, int victim, const char[] weaponKey, int hitgroup, int dmgType, int dmg)
{
    if (!Mutiny_IsValidHuman(receiver)) return;

    char wepName[48];
    ResolveWeaponDisplayName(receiver, weaponKey, wepName, sizeof(wepName));

    if (g_cvShowHitgroup.BoolValue)
    {
        char hgName[32];
        GetHitgroupName(receiver, hitgroup, dmgType, hgName, sizeof(hgName));
        Mutiny_PrintToChat(receiver, "%t", "FF_HitWithPart", attacker, wepName, victim, hgName, dmg);
    }
    else
    {
        Mutiny_PrintToChat(receiver, "%t", "FF_HitNoPart", attacker, wepName, victim, dmg);
    }
}

void PrintFFChatLine(int attacker, int victim, const char[] weaponKey, int hitgroup, int dmgType, int dmg)
{
    if (g_cvAnnounceTarget.IntValue == 1)
    {
        if (Mutiny_IsValidHuman(attacker))
        {
            PrintFFChatLineToClient(attacker, attacker, victim, weaponKey, hitgroup, dmgType, dmg);
        }
        if (Mutiny_IsValidHuman(victim) && victim != attacker)
        {
            PrintFFChatLineToClient(victim, attacker, victim, weaponKey, hitgroup, dmgType, dmg);
        }
    }
    else
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (Mutiny_IsValidHuman(i))
            {
                PrintFFChatLineToClient(i, attacker, victim, weaponKey, hitgroup, dmgType, dmg);
            }
        }
    }
}

void FlushAllPendingFF()
{
    for (int a = 1; a <= MaxClients; a++)
    {
        for (int v = 1; v <= MaxClients; v++)
        {
            if (g_hPendingTimer[a][v] != null)
            {
                delete g_hPendingTimer[a][v];
                int totalDmg = g_iPendingDmg[a][v];
                int hitgroup = g_iPendingHitgroup[a][v];
                int dmgType  = g_iPendingDmgType[a][v];
                char wepName[48];
                strcopy(wepName, sizeof(wepName), g_sPendingWeapon[a][v]);

                g_iPendingDmg[a][v] = 0;
                g_iPendingHitgroup[a][v] = 0;
                g_iPendingDmgType[a][v] = 0;
                g_sPendingWeapon[a][v][0] = '\0';

                if (g_cvAnnounce.BoolValue && totalDmg > 0 && float(totalDmg) >= g_cvMinDmg.FloatValue
                    && Mutiny_IsValidClient(a) && Mutiny_IsValidClient(v))
                {
                    PrintFFChatLine(a, v, wepName, hitgroup, dmgType, totalDmg);
                }
            }
        }
    }
}

void ClearAllPendingTimers()
{
    for (int a = 1; a <= MaxClients; a++)
    {
        for (int v = 1; v <= MaxClients; v++)
        {
            delete g_hPendingTimer[a][v];
            g_iPendingDmg[a][v] = 0;
            g_iPendingHitgroup[a][v] = 0;
            g_iPendingDmgType[a][v] = 0;
            g_sPendingWeapon[a][v][0] = '\0';
        }
    }
}

// ============================================================================
// Commands & Summary Reports (Chat + Console)
// ============================================================================
public Action Cmd_ShowFFStats(int client, int args)
{
    if (client == 0 || GetCmdReplySource() == SM_REPLY_TO_CONSOLE)
    {
        PrintFFTableToConsole(client, "FF_Title_Table", false);
        return Plugin_Handled;
    }
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;

    if (!HasAnyFFActivity(false))
    {
        Mutiny_PrintToChatTag(client, "%t", "FF_NoActivity");
        return Plugin_Handled;
    }

    PrintFFSummaryToClient(client, "FF_Title_Rank", false);
    PrintFFTableToConsole(client, "FF_Title_Table", false);
    Mutiny_PrintToChatTag(client, "%t", "FF_ConsoleHint");
    return Plugin_Handled;
}

void BroadcastFFSummary(const char[] titlePhrase, bool chapterOnly)
{
    int topShooter  = FindTopIndex(FFField_Dealt, chapterOnly);
    int topVictim   = FindTopIndex(FFField_Taken, chapterOnly);
    int topHeadshot = FindTopIndex(FFField_Headshots, chapterOnly);
    int topTK       = FindTopIndex(FFField_TeamKills, chapterOnly);

    FFStatRecord rec;
    char dispName[80], title[96];

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;

        FormatEx(title, sizeof(title), "%T", titlePhrase, i);
        Mutiny_PrintToChat(i, "{green}================ %s ================{default}", title);
        if (topShooter != -1)
        {
            g_hFFList.GetArray(topShooter, rec);
            FormatFFDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            int d = chapterOnly ? rec.chapDealt : rec.dealt;
            int h = chapterOnly ? rec.chapDealtHits : rec.dealtHits;
            Mutiny_PrintToChat(i, "%t", "FF_Award_Shooter", dispName, d, h);
        }
        if (topVictim != -1)
        {
            g_hFFList.GetArray(topVictim, rec);
            FormatFFDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            int t = chapterOnly ? rec.chapTaken : rec.taken;
            int th = chapterOnly ? rec.chapTakenHits : rec.takenHits;
            Mutiny_PrintToChat(i, "%t", "FF_Award_Victim", dispName, t, th);
        }
        if (topHeadshot != -1)
        {
            g_hFFList.GetArray(topHeadshot, rec);
            FormatFFDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            int hs = chapterOnly ? rec.chapHeadshots : rec.headshots;
            Mutiny_PrintToChat(i, "%t", "FF_Award_Headshot", dispName, hs);
        }
        if (topTK != -1)
        {
            g_hFFList.GetArray(topTK, rec);
            FormatFFDisplayName(i, rec.key, rec.name, dispName, sizeof(dispName));
            int tk = chapterOnly ? rec.chapTeamKills : rec.teamKills;
            Mutiny_PrintToChat(i, "%t", "FF_Award_TK", dispName, tk);
        }
        Mutiny_PrintToChat(i, "{green}===================================================={default}");
        PrintFFTableToConsole(i, titlePhrase, chapterOnly);
    }
}

void PrintFFSummaryToClient(int client, const char[] titlePhrase, bool chapterOnly)
{
    int topShooter  = FindTopIndex(FFField_Dealt, chapterOnly);
    int topVictim   = FindTopIndex(FFField_Taken, chapterOnly);
    int topHeadshot = FindTopIndex(FFField_Headshots, chapterOnly);
    int topTK       = FindTopIndex(FFField_TeamKills, chapterOnly);

    FFStatRecord rec;
    char dispName[80], title[96];
    FormatEx(title, sizeof(title), "%T", titlePhrase, client);
    Mutiny_PrintToChat(client, "{green}=== %s ==={default}", title);
    if (topShooter != -1)
    {
        g_hFFList.GetArray(topShooter, rec);
        FormatFFDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        int d = chapterOnly ? rec.chapDealt : rec.dealt;
        int h = chapterOnly ? rec.chapDealtHits : rec.dealtHits;
        Mutiny_PrintToChat(client, "%t", "FF_Short_Shooter", dispName, d, h);
    }
    if (topVictim != -1)
    {
        g_hFFList.GetArray(topVictim, rec);
        FormatFFDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        int t = chapterOnly ? rec.chapTaken : rec.taken;
        int th = chapterOnly ? rec.chapTakenHits : rec.takenHits;
        Mutiny_PrintToChat(client, "%t", "FF_Short_Victim", dispName, t, th);
    }
    if (topHeadshot != -1)
    {
        g_hFFList.GetArray(topHeadshot, rec);
        FormatFFDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        int hs = chapterOnly ? rec.chapHeadshots : rec.headshots;
        Mutiny_PrintToChat(client, "%t", "FF_Short_Headshot", dispName, hs);
    }
    if (topTK != -1)
    {
        g_hFFList.GetArray(topTK, rec);
        FormatFFDisplayName(client, rec.key, rec.name, dispName, sizeof(dispName));
        int tk = chapterOnly ? rec.chapTeamKills : rec.teamKills;
        Mutiny_PrintToChat(client, "%t", "FF_Short_TK", dispName, tk);
    }

    int myIdx = GetOrCreateFFIndex(client, false);
    if (myIdx != -1)
    {
        g_hFFList.GetArray(myIdx, rec);
        int myD  = chapterOnly ? rec.chapDealt     : rec.dealt;
        int myH  = chapterOnly ? rec.chapDealtHits : rec.dealtHits;
        int myHS = chapterOnly ? rec.chapHeadshots : rec.headshots;
        int myT  = chapterOnly ? rec.chapTaken     : rec.taken;
        Mutiny_PrintToChat(client, "%t", "FF_SelfStats", myD, myH, myHS, myT);
    }
    else
    {
        Mutiny_PrintToChat(client, "%t", "FF_SelfStats", 0, 0, 0, 0);
    }
}

void PrintFFTableToConsole(int client, const char[] titlePhrase, bool chapterOnly)
{
    int lang = (client > 0) ? client : LANG_SERVER;
    char title[96], header[128], stOnline[24], stLeft[24];
    FormatEx(title, sizeof(title), "%T", titlePhrase, lang);
    FormatEx(header, sizeof(header), "%T", "FF_Console_Header", lang);
    FormatEx(stOnline, sizeof(stOnline), "%T", "Status_Online", lang);
    FormatEx(stLeft, sizeof(stLeft), "%T", "Status_Left", lang);

    PrintLine(client, "==============================================================================");
    PrintLine(client, " %s", title);
    PrintLine(client, " %s", header);
    PrintLine(client, "------------------------------------------------------------------------------");
    int len = g_hFFList.Length;
    FFStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hFFList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        int d  = chapterOnly ? rec.chapDealt     : rec.dealt;
        int h  = chapterOnly ? rec.chapDealtHits : rec.dealtHits;
        int hs = chapterOnly ? rec.chapHeadshots : rec.headshots;
        int t  = chapterOnly ? rec.chapTaken     : rec.taken;
        int tk = chapterOnly ? rec.chapTeamKills : rec.teamKills;
        if (d == 0 && t == 0 && tk == 0) continue;
        PrintLine(client, " %-22s | %-6s | %8d | %4d | %4d | %6d | %4d",
            rec.name, IsFFKeyOnline(rec.key) ? stOnline : stLeft, d, h, hs, t, tk);
    }
    PrintLine(client, "==============================================================================");
}

void PrintLine(int client, const char[] fmt, any ...)
{
    char buf[256];
    VFormat(buf, sizeof(buf), fmt, 3);
    if (client == 0) ReplyToCommand(client, "%s", buf);
    else PrintToConsole(client, "%s", buf);
}

// ============================================================================
// Weapon & Hitgroup Friendly Names (Localized per receiver)
// ============================================================================
void GetHitgroupName(int langClient, int hitgroup, int dmgType, char[] buf, int maxlen)
{
    if ((dmgType & DMG_BURN) != 0 || (dmgType & DMG_IGNITE) != 0)
    {
        FormatEx(buf, maxlen, "%T", "HG_Burn", langClient);
        return;
    }
    if ((dmgType & DMG_BLAST) != 0 || (dmgType & DMG_BLAST_SURFACE) != 0)
    {
        FormatEx(buf, maxlen, "%T", "HG_Blast", langClient);
        return;
    }

    switch (hitgroup)
    {
        case 1:  FormatEx(buf, maxlen, "%T", "HG_Head", langClient);
        case 2:  FormatEx(buf, maxlen, "%T", "HG_Chest", langClient);
        case 3:  FormatEx(buf, maxlen, "%T", "HG_Stomach", langClient);
        case 4:  FormatEx(buf, maxlen, "%T", "HG_LeftArm", langClient);
        case 5:  FormatEx(buf, maxlen, "%T", "HG_RightArm", langClient);
        case 6:  FormatEx(buf, maxlen, "%T", "HG_LeftLeg", langClient);
        case 7:  FormatEx(buf, maxlen, "%T", "HG_RightLeg", langClient);
        default: FormatEx(buf, maxlen, "%T", "HG_Body", langClient);
    }
}

void ResolveWeaponDisplayName(int langClient, const char[] weaponKey, char[] buf, int maxlen)
{
    if (StrContains(weaponKey, "Wep_") == 0)
    {
        FormatEx(buf, maxlen, "%T", weaponKey, langClient);
    }
    else if (weaponKey[0] != '\0')
    {
        strcopy(buf, maxlen, weaponKey);
    }
    else
    {
        FormatEx(buf, maxlen, "%T", "Wep_Unknown", langClient);
    }
}

void FormatFriendlyWeaponName(int attacker, const char[] rawWeapon, int dmgType, char[] buf, int maxlen)
{
    if ((dmgType & DMG_BURN) != 0 || (dmgType & DMG_IGNITE) != 0 || StrEqual(rawWeapon, "inferno", false) || StrEqual(rawWeapon, "entityflame", false) || StrEqual(rawWeapon, "molotov", false))
    {
        strcopy(buf, maxlen, "Wep_Fire");
        return;
    }
    if (StrEqual(rawWeapon, "grenade_launcher_projectile", false) || StrEqual(rawWeapon, "grenade_launcher", false))
    {
        strcopy(buf, maxlen, "Wep_GrenadeLauncher");
        return;
    }
    if ((dmgType & DMG_BLAST) != 0 || (dmgType & DMG_BLAST_SURFACE) != 0 || StrEqual(rawWeapon, "pipe_bomb", false))
    {
        strcopy(buf, maxlen, "Wep_Blast");
        return;
    }

    if (StrEqual(rawWeapon, "melee", false))
    {
        int activeWep = GetEntPropEnt(attacker, Prop_Send, "m_hActiveWeapon");
        if (activeWep > MaxClients && IsValidEntity(activeWep) && HasEntProp(activeWep, Prop_Data, "m_strMapSetScriptName"))
        {
            char meleeName[32];
            GetEntPropString(activeWep, Prop_Data, "m_strMapSetScriptName", meleeName, sizeof(meleeName));
            if (StrEqual(meleeName, "katana", false))            { strcopy(buf, maxlen, "Wep_Katana"); return; }
            if (StrEqual(meleeName, "fireaxe", false))           { strcopy(buf, maxlen, "Wep_Fireaxe"); return; }
            if (StrEqual(meleeName, "machete", false))           { strcopy(buf, maxlen, "Wep_Machete"); return; }
            if (StrEqual(meleeName, "crowbar", false))           { strcopy(buf, maxlen, "Wep_Crowbar"); return; }
            if (StrEqual(meleeName, "frying_pan", false))        { strcopy(buf, maxlen, "Wep_FryingPan"); return; }
            if (StrEqual(meleeName, "electric_guitar", false))   { strcopy(buf, maxlen, "Wep_Guitar"); return; }
            if (StrEqual(meleeName, "baseball_bat", false))      { strcopy(buf, maxlen, "Wep_BaseballBat"); return; }
            if (StrEqual(meleeName, "cricket_bat", false))       { strcopy(buf, maxlen, "Wep_CricketBat"); return; }
            if (StrEqual(meleeName, "golfclub", false))          { strcopy(buf, maxlen, "Wep_GolfClub"); return; }
            if (StrEqual(meleeName, "tonfa", false))             { strcopy(buf, maxlen, "Wep_Tonfa"); return; }
            if (StrEqual(meleeName, "knife", false))             { strcopy(buf, maxlen, "Wep_Knife"); return; }
            if (StrEqual(meleeName, "shovel", false))            { strcopy(buf, maxlen, "Wep_Shovel"); return; }
            if (StrEqual(meleeName, "pitchfork", false))         { strcopy(buf, maxlen, "Wep_Pitchfork"); return; }
        }
        strcopy(buf, maxlen, "Wep_Melee");
        return;
    }

    if (StrEqual(rawWeapon, "rifle_ak47", false))        { strcopy(buf, maxlen, "Wep_AK47"); return; }
    if (StrEqual(rawWeapon, "rifle", false))             { strcopy(buf, maxlen, "Wep_M16"); return; }
    if (StrEqual(rawWeapon, "rifle_desert", false))      { strcopy(buf, maxlen, "Wep_SCAR"); return; }
    if (StrEqual(rawWeapon, "rifle_sg552", false))       { strcopy(buf, maxlen, "Wep_SG552"); return; }
    if (StrEqual(rawWeapon, "rifle_m60", false))         { strcopy(buf, maxlen, "Wep_M60"); return; }
    if (StrEqual(rawWeapon, "smg", false))               { strcopy(buf, maxlen, "Wep_UZI"); return; }
    if (StrEqual(rawWeapon, "smg_silenced", false))      { strcopy(buf, maxlen, "Wep_Mac10"); return; }
    if (StrEqual(rawWeapon, "smg_mp5", false))           { strcopy(buf, maxlen, "Wep_MP5"); return; }
    if (StrEqual(rawWeapon, "pumpshotgun", false))       { strcopy(buf, maxlen, "Wep_PumpShotgun"); return; }
    if (StrEqual(rawWeapon, "shotgun_chrome", false))    { strcopy(buf, maxlen, "Wep_ChromeShotgun"); return; }
    if (StrEqual(rawWeapon, "autoshotgun", false))       { strcopy(buf, maxlen, "Wep_AutoShotgun"); return; }
    if (StrEqual(rawWeapon, "shotgun_spas", false))      { strcopy(buf, maxlen, "Wep_SPAS12"); return; }
    if (StrEqual(rawWeapon, "hunting_rifle", false))     { strcopy(buf, maxlen, "Wep_HuntingRifle"); return; }
    if (StrEqual(rawWeapon, "sniper_military", false))   { strcopy(buf, maxlen, "Wep_MilitarySniper"); return; }
    if (StrEqual(rawWeapon, "sniper_awp", false))        { strcopy(buf, maxlen, "Wep_AWP"); return; }
    if (StrEqual(rawWeapon, "sniper_scout", false))      { strcopy(buf, maxlen, "Wep_Scout"); return; }
    if (StrEqual(rawWeapon, "pistol_magnum", false))     { strcopy(buf, maxlen, "Wep_Magnum"); return; }
    if (StrEqual(rawWeapon, "pistol", false))            { strcopy(buf, maxlen, "Wep_Pistol"); return; }
    if (StrEqual(rawWeapon, "chainsaw", false))          { strcopy(buf, maxlen, "Wep_Chainsaw"); return; }
    if (StrEqual(rawWeapon, "prop_minigun", false) || StrEqual(rawWeapon, "prop_minigun_l4d1", false))
    {
        strcopy(buf, maxlen, "Wep_Minigun");
        return;
    }

    if (rawWeapon[0] != '\0')
    {
        strcopy(buf, maxlen, rawWeapon);
    }
    else
    {
        strcopy(buf, maxlen, "Wep_Unknown");
    }
}

// ============================================================================
// Stats Helpers
// ============================================================================
int GetFFFieldValue(const FFStatRecord rec, FFStatField field, bool chapterOnly)
{
    switch (field)
    {
        case FFField_Dealt:     return chapterOnly ? rec.chapDealt     : rec.dealt;
        case FFField_Taken:     return chapterOnly ? rec.chapTaken     : rec.taken;
        case FFField_Headshots: return chapterOnly ? rec.chapHeadshots : rec.headshots;
        case FFField_TeamKills: return chapterOnly ? rec.chapTeamKills : rec.teamKills;
    }
    return 0;
}

int FindTopIndex(FFStatField field, bool chapterOnly)
{
    int best = -1;
    int bestVal = 0;
    int len = g_hFFList.Length;
    FFStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hFFList.GetArray(i, rec);
        if (rec.name[0] == '\0') continue;
        int val = GetFFFieldValue(rec, field, chapterOnly);
        if (val > bestVal)
        {
            bestVal = val;
            best = i;
        }
    }
    return best;
}

bool HasAnyFFActivity(bool chapterOnly)
{
    int len = g_hFFList.Length;
    FFStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hFFList.GetArray(i, rec);
        if (chapterOnly)
        {
            if (rec.chapDealt > 0 || rec.chapTaken > 0 || rec.chapTeamKills > 0)
            {
                return true;
            }
        }
        else
        {
            if (rec.dealt > 0 || rec.taken > 0 || rec.teamKills > 0)
            {
                return true;
            }
        }
    }
    return false;
}

void ResetChapterFFStats()
{
    int len = g_hFFList.Length;
    FFStatRecord rec;
    for (int i = 0; i < len; i++)
    {
        g_hFFList.GetArray(i, rec);
        rec.chapDealt = 0;
        rec.chapDealtHits = 0;
        rec.chapHeadshots = 0;
        rec.chapTaken = 0;
        rec.chapTakenHits = 0;
        rec.chapTeamKills = 0;
        g_hFFList.SetArray(i, rec);
    }
}

void ResetAllFFStats()
{
    g_hFFList.Clear();
    g_hFFMap.Clear();
}

// ============================================================================
// Friendly Fire Counter-Mutiny Invite (Optional, respects Core slot limits)
// ============================================================================
void TryTriggerFFRevengeInvite(int victim, int dmg)
{
    if (!g_cvRevengeEnable.BoolValue || !Mutiny_IsCoreAvailable())
    {
        return;
    }
    if (!Mutiny_IsValidHuman(victim) || GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(victim))
    {
        return;
    }
    if (Mutiny_IsMutinied(victim) || !Mutiny_GetClientOptIn(victim))
    {
        return;
    }

    g_iFFRevengeAccum[victim] += dmg;
    int threshold = g_cvRevengeThreshold.IntValue;
    if (g_iFFRevengeAccum[victim] < threshold)
    {
        return;
    }

    float now = GetGameTime();
    if (now < g_fFFRevengeNextTime[victim] || g_bFFRevengePromptOpen[victim])
    {
        return;
    }

    int totalTaken = g_iFFRevengeAccum[victim];
    g_iFFRevengeAccum[victim] = 0;
    g_fFFRevengeNextTime[victim] = now + g_cvRevengeCooldown.FloatValue;

    char deny[128];
    if (!Mutiny_CanTurn(victim, MutinyReason_FFKing, 0, deny, sizeof(deny), false, false))
    {
        Mutiny_PrintToChatTag(victim, "%t", "FF_Revenge_Failed", deny);
        return;
    }

    g_bFFRevengePromptOpen[victim] = true;
    Mutiny_PrintToChatTag(victim, "%t", "FF_Revenge_PromptChat", totalTaken);
    ShowFFRevengeMenu(victim, totalTaken);
}

void ShowFFRevengeMenu(int client, int totalTaken)
{
    Menu menu = new Menu(MenuHandler_FFRevenge);
    menu.SetTitle("%T", "FF_Revenge_MenuTitle", client, totalTaken);
    Mutiny_AddMenuItemT(menu, "0",  client, "%t", "FF_Revenge_MenuRandom");
    Mutiny_AddMenuItemT(menu, "3",  client, "%t", "Class_Hunter");
    Mutiny_AddMenuItemT(menu, "5",  client, "%t", "Class_Jockey");
    Mutiny_AddMenuItemT(menu, "6",  client, "%t", "Class_Charger");
    Mutiny_AddMenuItemT(menu, "1",  client, "%t", "Class_Smoker");
    Mutiny_AddMenuItemT(menu, "2",  client, "%t", "Class_Boomer");
    Mutiny_AddMenuItemT(menu, "4",  client, "%t", "Class_Spitter");
    Mutiny_AddMenuItemT(menu, "no", client, "%t", "FF_Revenge_MenuDecline");
    menu.ExitButton = true;
    if (!menu.Display(client, 15))
    {
        g_bFFRevengePromptOpen[client] = false;
    }
}

public int MenuHandler_FFRevenge(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Cancel)
    {
        if (client > 0 && client <= MaxClients)
        {
            g_bFFRevengePromptOpen[client] = false;
        }
    }
    else if (action == MenuAction_Select && Mutiny_IsValidHuman(client))
    {
        g_bFFRevengePromptOpen[client] = false;

        char info[8];
        menu.GetItem(item, info, sizeof(info));
        if (StrEqual(info, "no"))
        {
            Mutiny_PrintToChatTag(client, "%t", "FF_Revenge_Declined");
            return 0;
        }

        if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue || !g_cvRevengeEnable.BoolValue)
        {
            Mutiny_PrintToChatTag(client, "%t", "FF_Revenge_FailedGeneric");
            return 0;
        }

        int zc = StringToInt(info);
        if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
        {
            zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        }

        char deny[128];
        if (!Mutiny_CanTurn(client, MutinyReason_FFKing, zc, deny, sizeof(deny), false, false))
        {
            Mutiny_PrintToChatTag(client, "%t", "FF_Revenge_Failed", deny);
            return 0;
        }

        bool ok = Mutiny_RequestTurn(
            client,
            MutinyReason_FFKing,
            MutinySpawn_Ghost,
            zc,
            g_cvRevengeDuration.FloatValue,
            0,
            false,
            false,
            g_cvRevengeMaxSpawns.IntValue
        );
        if (ok)
        {
            char zName[32];
            Mutiny_GetZombieName(zc, zName, sizeof(zName));
            Mutiny_PrintToChatTag(client, "%t", "FF_Revenge_Success", zName);
        }
        else
        {
            Mutiny_PrintToChatTag(client, "%t", "FF_Revenge_FailedGeneric");
        }
    }
    return 0;
}
