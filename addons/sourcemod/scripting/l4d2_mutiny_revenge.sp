#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <l4d2_mutiny>

public Plugin myinfo =
{
    name        = "Left4Mutiny - Death Infected",
    author      = "早八时睡觉的你",
    description = "死后特感客串模块：默认玩家任意死亡即可客串特感，被救活前无限续命并计数，救活后AI暂代至超限回归，保留黑死复仇彩蛋",
    version     = L4D2_MUTINY_VERSION,
    url         = "https://github.com/PureAmaya/Left4Mutiny"
};

ConVar g_cvEnable;
ConVar g_cvTkOnly;
ConVar g_cvAttribWindow;
ConVar g_cvAttribMinDmg;
ConVar g_cvAutoPrompt;
ConVar g_cvDuration;
ConVar g_cvMaxSpawns;

bool   g_bEligible[MAXPLAYERS + 1];
bool   g_bDeclinedThisDeath[MAXPLAYERS + 1];
int    g_iLastFFAttackerUid[MAXPLAYERS + 1];
float  g_fLastFFTime[MAXPLAYERS + 1];
float  g_fRecentFFDmg[MAXPLAYERS + 1];
Handle g_hSlotNotifyTimer = null;

public void OnPluginStart()
{
    LoadTranslations("l4d2_mutiny.phrases");

    g_cvEnable       = CreateConVar("l4d2_mutiny_revenge_enable", "1", "是否启用死后特感客串模块 (!mrevenge)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvTkOnly       = CreateConVar("l4d2_mutiny_death_tk_only", "0", "触发条件 (0=玩家任意死亡均可当特感, 1=仅限被队友误杀/黑死触发)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvAttribWindow = CreateConVar("l4d2_mutiny_revenge_attrib_sec", "10.0", "倒地/高额友伤致死归因时间窗口(秒，用于记录仇人与复仇彩蛋)", FCVAR_NOTIFY, true, 0.0, true, 30.0);
    g_cvAttribMinDmg = CreateConVar("l4d2_mutiny_revenge_attrib_dmg", "30.0", "归因窗口内触发队友致死归因的最低友伤", FCVAR_NOTIFY, true, 1.0, true, 200.0);
    g_cvAutoPrompt   = CreateConVar("l4d2_mutiny_revenge_auto_prompt", "1", "玩家死亡后是否自动弹出客串特感菜单", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvDuration     = CreateConVar("l4d2_mutiny_revenge_duration", "0.0", "死后客串限时(秒, 0=不限时，按被救活+最大死亡次数结束)", FCVAR_NOTIFY, true, 0.0, true, 600.0);
    g_cvMaxSpawns    = CreateConVar("l4d2_mutiny_revenge_max_spawns", "0", "死后客串最大特感死亡次数 (0=使用Core默认值)", FCVAR_NOTIFY, true, 0.0, true, 20.0);

    AutoExecConfig(true, "l4d2_mutiny_revenge");

    RegConsoleCmd("sm_mrevenge", Cmd_Revenge, "阵亡后申请客串特感");

    HookEvent("player_hurt",      Event_PlayerHurt);
    HookEvent("player_death",     Event_PlayerDeath);
    HookEvent("survivor_rescued", Event_SurvivorBack);
    HookEvent("defibrillator_used", Event_DefibBack);
    HookEvent("round_start",      Event_Reset, EventHookMode_PostNoCopy);
    HookEvent("round_end",        Event_Reset, EventHookMode_PostNoCopy);
    HookEvent("map_transition",   Event_Reset, EventHookMode_PostNoCopy);
}

public void OnPluginEnd()
{
    delete g_hSlotNotifyTimer;
}

public void OnMapEnd()
{
    delete g_hSlotNotifyTimer;
}

public void Mutiny_OnEnableChanged(bool enabled)
{
    if (!enabled)
    {
        delete g_hSlotNotifyTimer;
        for (int i = 1; i <= MaxClients; i++)
        {
            g_bEligible[i] = false;
            g_bDeclinedThisDeath[i] = false;
        }
    }
}

public void Mutiny_OnEnd(int client, MutinyReason reason, MutinyReturnReason returnReason, int deathCount)
{
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue)
    {
        return;
    }
    if (returnReason == MutinyReturn_RoundEnd || returnReason == MutinyReturn_SafeRoomAllIn)
    {
        return;
    }

    // Coalesce multiple returns within 0.4s into a single slot-available check for waiting dead players
    delete g_hSlotNotifyTimer;
    g_hSlotNotifyTimer = CreateTimer(0.40, Timer_NotifyWaitingDeadPlayers, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_NotifyWaitingDeadPlayers(Handle timer)
{
    g_hSlotNotifyTimer = null;
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue)
    {
        return Plugin_Stop;
    }
    if (Mutiny_IsInSafeRoomBlockZone() || Mutiny_GetActiveCount() >= Mutiny_GetMaxActiveSlots())
    {
        return Plugin_Stop;
    }

    char deny[64];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || IsPlayerAlive(i))
        {
            continue;
        }
        if (Mutiny_IsMutinied(i) || g_bDeclinedThisDeath[i])
        {
            continue;
        }
        if (g_cvTkOnly.BoolValue && !g_bEligible[i])
        {
            continue;
        }
        if (!Mutiny_GetClientOptIn(i))
        {
            continue;
        }
        if (!Mutiny_CanTurn(i, MutinyReason_DeathRevenge, 0, deny, sizeof(deny), false, true))
        {
            continue;
        }

        if (g_cvAutoPrompt.BoolValue)
        {
            PrintToChat(i, "%T \x04特感名额已空出！\x01已为你弹出客串菜单，也可直接输入 \x04!mrevenge\x01 补位！", "Tag", i);
            ShowDeathInfectedMenu(i);
        }
        else
        {
            PrintToChat(i, "%T \x04特感名额已空出！\x01输入 \x04!mrevenge\x01 即可补位客串特感！", "Tag", i);
        }
    }
    return Plugin_Stop;
}

public void OnClientDisconnect(int client)
{
    ResetClient(client);
}

public void Event_Reset(Event event, const char[] name, bool dontBroadcast)
{
    delete g_hSlotNotifyTimer;
    for (int i = 1; i <= MaxClients; i++)
    {
        ResetClient(i);
    }
}

public void Event_SurvivorBack(Event event, const char[] name, bool dontBroadcast)
{
    int victim = GetClientOfUserId(event.GetInt("victim"));
    if (victim > 0 && victim <= MaxClients)
    {
        g_bEligible[victim] = false;
        g_bDeclinedThisDeath[victim] = false;
    }
}

public void Event_DefibBack(Event event, const char[] name, bool dontBroadcast)
{
    int subject = GetClientOfUserId(event.GetInt("subject"));
    if (subject > 0 && subject <= MaxClients)
    {
        g_bEligible[subject] = false;
        g_bDeclinedThisDeath[subject] = false;
    }
}

public void Event_PlayerHurt(Event event, const char[] name, bool dontBroadcast)
{
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue) return;

    int victim   = GetClientOfUserId(event.GetInt("userid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));
    if (!Mutiny_IsValidHuman(victim) || !Mutiny_IsValidHuman(attacker) || victim == attacker)
    {
        return;
    }
    if (GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR || GetClientTeam(attacker) != MUTINY_TEAM_SURVIVOR)
    {
        return;
    }

    float dmg = float(event.GetInt("dmg_health"));
    float now = GetGameTime();
    int attackerUid = GetClientUserId(attacker);

    if (g_iLastFFAttackerUid[victim] != attackerUid || (now - g_fLastFFTime[victim]) > g_cvAttribWindow.FloatValue)
    {
        g_iLastFFAttackerUid[victim] = attackerUid;
        g_fRecentFFDmg[victim] = dmg;
    }
    else
    {
        g_fRecentFFDmg[victim] += dmg;
    }
    g_fLastFFTime[victim] = now;
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue) return;

    int victimUid = event.GetInt("userid");
    int victim = GetClientOfUserId(victimUid);
    if (!Mutiny_IsValidHuman(victim) || GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR || Mutiny_IsMutinied(victim))
    {
        return;
    }

    int attacker = GetClientOfUserId(event.GetInt("attacker"));
    int killerUid = 0;

    if (Mutiny_IsValidHuman(attacker) && attacker != victim && GetClientTeam(attacker) == MUTINY_TEAM_SURVIVOR)
    {
        killerUid = GetClientUserId(attacker);
    }
    else if (g_iLastFFAttackerUid[victim] != 0
        && (GetGameTime() - g_fLastFFTime[victim]) <= g_cvAttribWindow.FloatValue
        && g_fRecentFFDmg[victim] >= g_cvAttribMinDmg.FloatValue)
    {
        killerUid = g_iLastFFAttackerUid[victim];
    }

    if (g_cvTkOnly.BoolValue && killerUid == 0)
    {
        return;
    }

    g_bEligible[victim] = true;
    g_bDeclinedThisDeath[victim] = false;
    Mutiny_SetKillerUserId(victim, killerUid);

    if (g_cvAutoPrompt.BoolValue && Mutiny_GetClientOptIn(victim))
    {
        CreateTimer(1.2, Timer_PromptDeathMenu, victimUid, TIMER_FLAG_NO_MAPCHANGE);
    }
    else
    {
        PrintToChat(victim, "%T 你已阵亡！在被队友救活前可输入 \x04!mrevenge\x01 客串特感玩耍！", "Tag", victim);
    }
}

public Action Timer_PromptDeathMenu(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsCoreAvailable() || !Mutiny_IsValidHuman(client) || !g_bEligible[client] || Mutiny_IsMutinied(client))
    {
        return Plugin_Stop;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || IsPlayerAlive(client))
    {
        return Plugin_Stop;
    }

    char deny[64];
    if (!Mutiny_CanTurn(client, MutinyReason_DeathRevenge, 0, deny, sizeof(deny), false, true))
    {
        PrintToChat(client, "%T %s（有空位时将自动提醒，也可随时输入 !mrevenge 重试）", "Tag", client, deny);
        return Plugin_Stop;
    }

    ShowDeathInfectedMenu(client);
    return Plugin_Stop;
}

void ShowDeathInfectedMenu(int client)
{
    int killer = GetClientOfUserId(Mutiny_GetKillerUserId(client));
    Menu menu = new Menu(MenuHandler_DeathMenu);
    if (Mutiny_IsValidHuman(killer))
    {
        menu.SetTitle("你被 %N 误杀/致死了！\n是否化身特感客串复仇？(救活前可无限续命)", killer);
    }
    else
    {
        menu.SetTitle("你已阵亡，观战太无聊？\n是否化身特感客串捣乱？(救活前可无限续命)");
    }
    menu.AddItem("0", "[随机] 随机特感立即客串！");
    menu.AddItem("3", "Hunter (飞扑复仇)");
    menu.AddItem("5", "Jockey (骑头捣乱)");
    menu.AddItem("6", "Charger (牛牛冲锋)");
    menu.AddItem("1", "Smoker (长舌拉人)");
    menu.AddItem("2", "Boomer (喷胆干扰)");
    menu.AddItem("4", "Spitter (吐痰封路)");
    menu.AddItem("no", "不了，安静躺平等救援");
    menu.ExitButton = true;
    menu.Display(client, 20);
}

public int MenuHandler_DeathMenu(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Select)
    {
        char info[8];
        menu.GetItem(item, info, sizeof(info));
        if (StrEqual(info, "no"))
        {
            g_bDeclinedThisDeath[client] = true;
            return 0;
        }

        int zc = StringToInt(info);
        if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
        {
            zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        }
        TryStartDeathInfected(client, zc);
    }
    return 0;
}

public Action Cmd_Revenge(int client, int args)
{
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue)
    {
        PrintToChat(client, "%T 死后特感客串功能当前已关闭。", "Tag", client);
        return Plugin_Handled;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || IsPlayerAlive(client))
    {
        PrintToChat(client, "%T 只有已阵亡的幸存者可以使用 !mrevenge 客串特感。", "Tag", client);
        return Plugin_Handled;
    }
    if (g_cvTkOnly.BoolValue && !g_bEligible[client])
    {
        PrintToChat(client, "%T 当前仅限被队友误杀后使用客串功能。", "Tag", client);
        return Plugin_Handled;
    }

    int zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
    TryStartDeathInfected(client, zc);
    return Plugin_Handled;
}

void TryStartDeathInfected(int client, int zombieClass)
{
    if (!Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || IsPlayerAlive(client))
    {
        return;
    }

    bool ok = Mutiny_RequestTurn(
        client,
        MutinyReason_DeathRevenge,
        MutinySpawn_Ghost,
        zombieClass,
        g_cvDuration.FloatValue,
        0,
        true,
        true,
        g_cvMaxSpawns.IntValue
    );
    if (ok)
    {
        g_bEligible[client] = false;
    }
}

void ResetClient(int client)
{
    g_bEligible[client] = false;
    g_bDeclinedThisDeath[client] = false;
    g_iLastFFAttackerUid[client] = 0;
    g_fLastFFTime[client] = 0.0;
    g_fRecentFFDmg[client] = 0.0;
}
