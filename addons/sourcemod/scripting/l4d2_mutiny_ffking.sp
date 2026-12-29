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

// Campaign-wide & per-chapter FF statistics keyed by Steam AccountID / SteamID
ArrayList g_hFFList = null;
StringMap g_hFFMap  = null;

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
    for (int i = 1; i <= MaxClients; i++)
    {
        delete g_hPendingTimer[client][i];
        delete g_hPendingTimer[i][client];
        g_iPendingDmg[client][i] = 0;
        g_iPendingDmg[i][client] = 0;
    }
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    g_bFinaleSummaryShown = false;
    ClearAllPendingTimers();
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
                BroadcastFFSummary("本关黑枪战报", true);
            }
        }
        else if (HasAnyFFActivity(false))
        {
            BroadcastFFSummary("本战役累计黑枪战报", false);
        }
    }
    // Always reset per-chapter counters for the next chapter while keeping campaign totals intact
    ResetChapterFFStats();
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
    BroadcastFFSummary("本战役黑枪总战报", false);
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

void FormatFFDisplayName(const char[] key, const char[] name, char[] out, int maxlen)
{
    if (IsFFKeyOnline(key))
    {
        strcopy(out, maxlen, name);
    }
    else
    {
        FormatEx(out, maxlen, "%s(已退出)", name);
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
                PrintToChat(attacker, "%T \x03[误杀惨案] \x05%N\x01 竟然亲手黑死了队友 \x05%N\x01！", "Tag", attacker, attacker, victim);
            }
            if (Mutiny_IsValidHuman(victim) && victim != attacker)
            {
                PrintToChat(victim, "%T \x03[误杀惨案] \x05%N\x01 竟然亲手黑死了队友 \x05%N\x01！", "Tag", victim, attacker, victim);
            }
        }
        else
        {
            PrintToChatAll("%T \x03[误杀惨案] \x05%N\x01 竟然亲手黑死了队友 \x05%N\x01！", "Tag", LANG_SERVER, attacker, victim);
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

void PrintFFChatLine(int attacker, int victim, const char[] weaponName, int hitgroup, int dmgType, int dmg)
{
    char msg[256];
    if (g_cvShowHitgroup.BoolValue)
    {
        char hgName[24];
        GetHitgroupName(hitgroup, dmgType, hgName, sizeof(hgName));
        FormatEx(msg, sizeof(msg),
            "\x04[黑枪播报]\x01 \x05%N\x01 用 \x04[%s]\x01 击中了 \x05%N\x01 的 \x03[%s]\x01，造成 \x03%d\x01 点伤害！",
            attacker, weaponName, victim, hgName, dmg
        );
    }
    else
    {
        FormatEx(msg, sizeof(msg),
            "\x04[黑枪播报]\x01 \x05%N\x01 用 \x04[%s]\x01 误伤了 \x05%N\x01，造成 \x03%d\x01 点伤害！",
            attacker, weaponName, victim, dmg
        );
    }

    if (g_cvAnnounceTarget.IntValue == 1)
    {
        if (Mutiny_IsValidHuman(attacker))
        {
            PrintToChat(attacker, "%s", msg);
        }
        if (Mutiny_IsValidHuman(victim) && victim != attacker)
        {
            PrintToChat(victim, "%s", msg);
        }
    }
    else
    {
        PrintToChatAll("%s", msg);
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
        PrintFFTableToConsole(client, "本战役黑枪战绩统计", false);
        return Plugin_Handled;
    }
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;

    if (!HasAnyFFActivity(false))
    {
        PrintToChat(client, "%T 本局大家都很友爱，还没有产生黑枪记录！", "Tag", client);
        return Plugin_Handled;
    }

    PrintFFSummaryToClient(client, "本战役黑枪战绩排行", false);
    PrintFFTableToConsole(client, "本战役黑枪战绩统计", false);
    PrintToChat(client, "%T 详细黑枪数据已输出至控制台（按 ~ 查看）。", "Tag", client);
    return Plugin_Handled;
}

void BroadcastFFSummary(const char[] title, bool chapterOnly)
{
    int topShooter  = FindTopIndex(FFField_Dealt, chapterOnly);
    int topVictim   = FindTopIndex(FFField_Taken, chapterOnly);
    int topHeadshot = FindTopIndex(FFField_Headshots, chapterOnly);
    int topTK       = FindTopIndex(FFField_TeamKills, chapterOnly);

    FFStatRecord rec;
    char dispName[80];
    PrintToChatAll("\x04================ %s ================\x01", title);
    if (topShooter != -1)
    {
        g_hFFList.GetArray(topShooter, rec);
        FormatFFDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        int d = chapterOnly ? rec.chapDealt : rec.dealt;
        int h = chapterOnly ? rec.chapDealtHits : rec.dealtHits;
        PrintToChatAll(" * \x04头号黑枪王\x01: \x05%s\x01 (打出友伤 \x03%d\x01 点 / %d 次)", dispName, d, h);
    }
    if (topVictim != -1)
    {
        g_hFFList.GetArray(topVictim, rec);
        FormatFFDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        int t = chapterOnly ? rec.chapTaken : rec.taken;
        int th = chapterOnly ? rec.chapTakenHits : rec.takenHits;
        PrintToChatAll(" * \x04头号受害者\x01: \x05%s\x01 (承受友伤 \x03%d\x01 点 / 被黑 %d 次)", dispName, t, th);
    }
    if (topHeadshot != -1)
    {
        g_hFFList.GetArray(topHeadshot, rec);
        FormatFFDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        int hs = chapterOnly ? rec.chapHeadshots : rec.headshots;
        PrintToChatAll(" * \x04队友爆头王\x01: \x05%s\x01 (精准爆队友头 \x03%d\x01 次)", dispName, hs);
    }
    if (topTK != -1)
    {
        g_hFFList.GetArray(topTK, rec);
        FormatFFDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        int tk = chapterOnly ? rec.chapTeamKills : rec.teamKills;
        PrintToChatAll(" * \x04真·团队杀手\x01: \x05%s\x01 (亲手黑死队友 \x03%d\x01 次)", dispName, tk);
    }
    PrintToChatAll("\x04====================================================\x01");

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;
        PrintFFTableToConsole(i, title, chapterOnly);
    }
}

void PrintFFSummaryToClient(int client, const char[] title, bool chapterOnly)
{
    int topShooter  = FindTopIndex(FFField_Dealt, chapterOnly);
    int topVictim   = FindTopIndex(FFField_Taken, chapterOnly);
    int topHeadshot = FindTopIndex(FFField_Headshots, chapterOnly);
    int topTK       = FindTopIndex(FFField_TeamKills, chapterOnly);

    FFStatRecord rec;
    char dispName[80];
    PrintToChat(client, "\x04=== %s ===\x01", title);
    if (topShooter != -1)
    {
        g_hFFList.GetArray(topShooter, rec);
        FormatFFDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        int d = chapterOnly ? rec.chapDealt : rec.dealt;
        int h = chapterOnly ? rec.chapDealtHits : rec.dealtHits;
        PrintToChat(client, " * \x04头号黑枪王\x01: \x05%s\x01 (%d伤 / %d次)", dispName, d, h);
    }
    if (topVictim != -1)
    {
        g_hFFList.GetArray(topVictim, rec);
        FormatFFDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        int t = chapterOnly ? rec.chapTaken : rec.taken;
        int th = chapterOnly ? rec.chapTakenHits : rec.takenHits;
        PrintToChat(client, " * \x04头号受害者\x01: \x05%s\x01 (挨了%d伤 / %d次)", dispName, t, th);
    }
    if (topHeadshot != -1)
    {
        g_hFFList.GetArray(topHeadshot, rec);
        FormatFFDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        int hs = chapterOnly ? rec.chapHeadshots : rec.headshots;
        PrintToChat(client, " * \x04队友爆头王\x01: \x05%s\x01 (%d次爆头)", dispName, hs);
    }
    if (topTK != -1)
    {
        g_hFFList.GetArray(topTK, rec);
        FormatFFDisplayName(rec.key, rec.name, dispName, sizeof(dispName));
        int tk = chapterOnly ? rec.chapTeamKills : rec.teamKills;
        PrintToChat(client, " * \x04团队杀手\x01: \x05%s\x01 (误杀%d次)", dispName, tk);
    }

    int myIdx = GetOrCreateFFIndex(client, false);
    if (myIdx != -1)
    {
        g_hFFList.GetArray(myIdx, rec);
        int myD  = chapterOnly ? rec.chapDealt     : rec.dealt;
        int myH  = chapterOnly ? rec.chapDealtHits : rec.dealtHits;
        int myHS = chapterOnly ? rec.chapHeadshots : rec.headshots;
        int myT  = chapterOnly ? rec.chapTaken     : rec.taken;
        PrintToChat(client, " * 你的记录: 打出 \x03%d\x01 伤(%d次/%d爆头) | 挨黑 \x03%d\x01 伤", myD, myH, myHS, myT);
    }
    else
    {
        PrintToChat(client, " * 你的记录: 打出 \x030\x01 伤(0次/0爆头) | 挨黑 \x030\x01 伤");
    }
}

void PrintFFTableToConsole(int client, const char[] title, bool chapterOnly)
{
    PrintLine(client, "==============================================================================");
    PrintLine(client, " %s", title);
    PrintLine(client, " 玩家名                  | 状态   | 打出黑枪 | 次数 | 爆头 | 挨黑枪 | 误杀");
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
            rec.name, IsFFKeyOnline(rec.key) ? "在线" : "已退出", d, h, hs, t, tk);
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
// Weapon & Hitgroup Friendly Names
// ============================================================================
void GetHitgroupName(int hitgroup, int dmgType, char[] buf, int maxlen)
{
    if ((dmgType & DMG_BURN) != 0 || (dmgType & DMG_IGNITE) != 0)
    {
        strcopy(buf, maxlen, "全身(灼烧)");
        return;
    }
    if ((dmgType & DMG_BLAST) != 0 || (dmgType & DMG_BLAST_SURFACE) != 0)
    {
        strcopy(buf, maxlen, "全身(爆炸)");
        return;
    }

    switch (hitgroup)
    {
        case 1:  strcopy(buf, maxlen, "头部");
        case 2:  strcopy(buf, maxlen, "胸部");
        case 3:  strcopy(buf, maxlen, "腹部");
        case 4:  strcopy(buf, maxlen, "左臂");
        case 5:  strcopy(buf, maxlen, "右臂");
        case 6:  strcopy(buf, maxlen, "左腿");
        case 7:  strcopy(buf, maxlen, "右腿");
        default: strcopy(buf, maxlen, "身体");
    }
}

void FormatFriendlyWeaponName(int attacker, const char[] rawWeapon, int dmgType, char[] buf, int maxlen)
{
    if ((dmgType & DMG_BURN) != 0 || (dmgType & DMG_IGNITE) != 0 || StrEqual(rawWeapon, "inferno", false) || StrEqual(rawWeapon, "entityflame", false) || StrEqual(rawWeapon, "molotov", false))
    {
        strcopy(buf, maxlen, "燃烧瓶/火焰");
        return;
    }
    if (StrEqual(rawWeapon, "grenade_launcher_projectile", false) || StrEqual(rawWeapon, "grenade_launcher", false))
    {
        strcopy(buf, maxlen, "榴弹发射器");
        return;
    }
    if ((dmgType & DMG_BLAST) != 0 || (dmgType & DMG_BLAST_SURFACE) != 0 || StrEqual(rawWeapon, "pipe_bomb", false))
    {
        strcopy(buf, maxlen, "爆炸物");
        return;
    }

    if (StrEqual(rawWeapon, "melee", false))
    {
        int activeWep = GetEntPropEnt(attacker, Prop_Send, "m_hActiveWeapon");
        if (activeWep > MaxClients && IsValidEntity(activeWep) && HasEntProp(activeWep, Prop_Data, "m_strMapSetScriptName"))
        {
            char meleeName[32];
            GetEntPropString(activeWep, Prop_Data, "m_strMapSetScriptName", meleeName, sizeof(meleeName));
            if (StrEqual(meleeName, "katana", false))            { strcopy(buf, maxlen, "武士刀"); return; }
            if (StrEqual(meleeName, "fireaxe", false))           { strcopy(buf, maxlen, "消防斧"); return; }
            if (StrEqual(meleeName, "machete", false))           { strcopy(buf, maxlen, "砍刀"); return; }
            if (StrEqual(meleeName, "crowbar", false))           { strcopy(buf, maxlen, "撬棍"); return; }
            if (StrEqual(meleeName, "frying_pan", false))        { strcopy(buf, maxlen, "平底锅"); return; }
            if (StrEqual(meleeName, "electric_guitar", false))   { strcopy(buf, maxlen, "电吉他"); return; }
            if (StrEqual(meleeName, "baseball_bat", false))      { strcopy(buf, maxlen, "棒球棍"); return; }
            if (StrEqual(meleeName, "cricket_bat", false))       { strcopy(buf, maxlen, "板球拍"); return; }
            if (StrEqual(meleeName, "golfclub", false))          { strcopy(buf, maxlen, "高尔夫球杆"); return; }
            if (StrEqual(meleeName, "tonfa", false))             { strcopy(buf, maxlen, "警棍"); return; }
            if (StrEqual(meleeName, "knife", false))             { strcopy(buf, maxlen, "小刀"); return; }
            if (StrEqual(meleeName, "shovel", false))            { strcopy(buf, maxlen, "铁铲"); return; }
            if (StrEqual(meleeName, "pitchfork", false))         { strcopy(buf, maxlen, "草叉"); return; }
        }
        strcopy(buf, maxlen, "近战武器");
        return;
    }

    if (StrEqual(rawWeapon, "rifle_ak47", false))        { strcopy(buf, maxlen, "AK-47"); return; }
    if (StrEqual(rawWeapon, "rifle", false))             { strcopy(buf, maxlen, "M16步枪"); return; }
    if (StrEqual(rawWeapon, "rifle_desert", false))      { strcopy(buf, maxlen, "三连发SCAR"); return; }
    if (StrEqual(rawWeapon, "rifle_sg552", false))       { strcopy(buf, maxlen, "SG552步枪"); return; }
    if (StrEqual(rawWeapon, "rifle_m60", false))         { strcopy(buf, maxlen, "M60机枪"); return; }
    if (StrEqual(rawWeapon, "smg", false))               { strcopy(buf, maxlen, "UZI冲锋枪"); return; }
    if (StrEqual(rawWeapon, "smg_silenced", false))      { strcopy(buf, maxlen, "消音冲锋枪"); return; }
    if (StrEqual(rawWeapon, "smg_mp5", false))           { strcopy(buf, maxlen, "MP5冲锋枪"); return; }
    if (StrEqual(rawWeapon, "pumpshotgun", false))       { strcopy(buf, maxlen, "木喷"); return; }
    if (StrEqual(rawWeapon, "shotgun_chrome", false))    { strcopy(buf, maxlen, "铁喷"); return; }
    if (StrEqual(rawWeapon, "autoshotgun", false))       { strcopy(buf, maxlen, "连喷M1014"); return; }
    if (StrEqual(rawWeapon, "shotgun_spas", false))      { strcopy(buf, maxlen, "SPAS-12连喷"); return; }
    if (StrEqual(rawWeapon, "hunting_rifle", false))     { strcopy(buf, maxlen, "木狙"); return; }
    if (StrEqual(rawWeapon, "sniper_military", false))   { strcopy(buf, maxlen, "连狙G3SG1"); return; }
    if (StrEqual(rawWeapon, "sniper_awp", false))        { strcopy(buf, maxlen, "AWP狙击枪"); return; }
    if (StrEqual(rawWeapon, "sniper_scout", false))      { strcopy(buf, maxlen, "鸟狙Scout"); return; }
    if (StrEqual(rawWeapon, "pistol_magnum", false))     { strcopy(buf, maxlen, "马格南手枪"); return; }
    if (StrEqual(rawWeapon, "pistol", false))            { strcopy(buf, maxlen, "手枪"); return; }
    if (StrEqual(rawWeapon, "chainsaw", false))          { strcopy(buf, maxlen, "电锯"); return; }
    if (StrEqual(rawWeapon, "prop_minigun", false) || StrEqual(rawWeapon, "prop_minigun_l4d1", false))
    {
        strcopy(buf, maxlen, "固定机枪");
        return;
    }

    if (rawWeapon[0] != '\0')
    {
        strcopy(buf, maxlen, rawWeapon);
    }
    else
    {
        strcopy(buf, maxlen, "未知武器");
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
