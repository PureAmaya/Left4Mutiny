#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <l4d2_mutiny>

public Plugin myinfo =
{
    name        = "Left4Mutiny - Voluntary",
    author      = "早八时睡觉的你",
    description = "存活主动反水模块：!mutiny / !mturn，支持提前预警播报与延迟变身、随机盲盒/自选特感",
    version     = L4D2_MUTINY_VERSION,
    url         = "https://github.com/PureAmaya/Left4Mutiny"
};

ConVar g_cvEnable;
ConVar g_cvDelay;
ConVar g_cvDuration;
ConVar g_cvMaxSpawns;
ConVar g_cvRandomOnly;
ConVar g_cvAllowMenu;
ConVar g_cvModuleCooldown;

bool   g_bPendingTurn[MAXPLAYERS + 1];
int    g_iPendingClass[MAXPLAYERS + 1];
Handle g_hDelayTimer[MAXPLAYERS + 1];
float  g_fNextUse[MAXPLAYERS + 1];

public void OnPluginStart()
{
    LoadTranslations("l4d2_mutiny.phrases");

    g_cvEnable         = CreateConVar("l4d2_mutiny_voluntary_enable", "1", "是否启用存活主动反水模块 (!mutiny / !mturn)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvDelay          = CreateConVar("l4d2_mutiny_voluntary_delay", "5.0", "存活玩家申请主动反水后的预警延迟秒数(期间全房播报即将变为感染者)", FCVAR_NOTIFY, true, 0.0, true, 30.0);
    g_cvDuration       = CreateConVar("l4d2_mutiny_voluntary_duration", "0.0", "主动反水最长持续秒数 (0=使用Core默认值)", FCVAR_NOTIFY, true, 0.0, true, 600.0);
    g_cvMaxSpawns      = CreateConVar("l4d2_mutiny_voluntary_max_spawns", "0", "主动反水最大特感死亡次数 (0=使用Core默认值)", FCVAR_NOTIFY, true, 0.0, true, 20.0);
    g_cvRandomOnly     = CreateConVar("l4d2_mutiny_voluntary_random_only", "1", "是否强制随机抽盲盒特感 (1=隐藏自选菜单直接随机[默认], 0=允许自选)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvAllowMenu      = CreateConVar("l4d2_mutiny_voluntary_menu", "0", "输入 !mutiny 无参数时是否弹出特感选择菜单 (0=直接随机[默认], 1=弹出菜单)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvModuleCooldown = CreateConVar("l4d2_mutiny_voluntary_cooldown", "90.0", "主动反水模块独立冷却时间(秒)", FCVAR_NOTIFY, true, 0.0, true, 600.0);

    AutoExecConfig(true, "l4d2_mutiny_voluntary");

    RegConsoleCmd("sm_mutiny",  Cmd_VoluntaryMutiny, "存活状态下申请主动反水变身特感");
    RegConsoleCmd("sm_mturn",   Cmd_VoluntaryMutiny, "存活状态下申请主动反水变身特感");
    RegConsoleCmd("sm_mcancel", Cmd_CancelPending,   "取消反水倒计时，或提前返回幸存者阵营");

    HookEvent("round_start",            Event_ResetPending, EventHookMode_PostNoCopy);
    HookEvent("round_end",              Event_ResetPending, EventHookMode_PostNoCopy);
    HookEvent("mission_lost",           Event_ResetPending, EventHookMode_PostNoCopy);
    HookEvent("map_transition",         Event_ResetPending, EventHookMode_PostNoCopy);
    HookEvent("player_death",           Event_PlayerDeath);
}

public void OnPluginEnd()
{
    ClearAllPending();
}

public void OnMapEnd()
{
    ClearAllPending();
}

public void Mutiny_OnEnableChanged(bool enabled)
{
    if (!enabled)
    {
        ClearAllPending();
    }
}

public void OnClientDisconnect(int client)
{
    CancelPending(client, false);
    g_fNextUse[client] = 0.0;
}

public void Event_ResetPending(Event event, const char[] name, bool dontBroadcast)
{
    ClearAllPending();
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (Mutiny_IsValidHuman(client) && g_bPendingTurn[client])
    {
        CancelPending(client, true);
    }
}

public Action Cmd_CancelPending(int client, int args)
{
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;
    if (g_bPendingTurn[client])
    {
        CancelPending(client, true);
        Mutiny_PrintToChatAllTag("%t", "Vol_CancelledAll", client);
        return Plugin_Handled;
    }

    if (Mutiny_IsCoreAvailable() && Mutiny_IsMutinied(client))
    {
        Mutiny_ForceReturn(client, MutinyReturn_Manual);
        return Plugin_Handled;
    }

    Mutiny_PrintToChatTag(client, "%t", "Vol_NotInMutiny");
    return Plugin_Handled;
}

public Action Cmd_VoluntaryMutiny(int client, int args)
{
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;

    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue)
    {
        Mutiny_PrintToChatTag(client, "%t", "Vol_Disabled");
        return Plugin_Handled;
    }
    if (g_bPendingTurn[client])
    {
        Mutiny_PrintToChatTag(client, "%t", "Vol_AlreadyPending");
        return Plugin_Handled;
    }

    float cd = g_fNextUse[client] - GetGameTime();
    if (cd > 0.0)
    {
        Mutiny_PrintToChatTag(client, "%t", "Vol_Cooldown", RoundToCeil(cd));
        return Plugin_Handled;
    }

    char deny[128];
    if (!Mutiny_CanTurn(client, MutinyReason_Voluntary, 0, deny, sizeof(deny), true, false))
    {
        Mutiny_PrintToChatTag(client, "%s", deny);
        return Plugin_Handled;
    }

    int chosenClass = 0;
    if (g_cvRandomOnly.BoolValue)
    {
        chosenClass = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        StartPendingMutiny(client, chosenClass);
        return Plugin_Handled;
    }

    if (args >= 1)
    {
        char arg[32];
        GetCmdArg(1, arg, sizeof(arg));
        chosenClass = ParseZombieClassArg(arg);
        if (chosenClass == 0)
        {
            chosenClass = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        }
        StartPendingMutiny(client, chosenClass);
        return Plugin_Handled;
    }

    if (g_cvAllowMenu.BoolValue)
    {
        ShowClassMenu(client);
    }
    else
    {
        chosenClass = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        StartPendingMutiny(client, chosenClass);
    }
    return Plugin_Handled;
}

void ShowClassMenu(int client)
{
    Menu menu = new Menu(MenuHandler_Class);
    menu.SetTitle("%T", "Vol_Menu_Title", client);
    Mutiny_AddMenuItemT(menu, "0", client, "%t", "Vol_Menu_Random");
    Mutiny_AddMenuItemT(menu, "3", client, "%t", "Class_Hunter");
    Mutiny_AddMenuItemT(menu, "5", client, "%t", "Class_Jockey");
    Mutiny_AddMenuItemT(menu, "6", client, "%t", "Class_Charger");
    Mutiny_AddMenuItemT(menu, "1", client, "%t", "Class_Smoker");
    Mutiny_AddMenuItemT(menu, "2", client, "%t", "Class_Boomer");
    Mutiny_AddMenuItemT(menu, "4", client, "%t", "Class_Spitter");
    menu.ExitButton = true;
    menu.Display(client, 15);
}

public int MenuHandler_Class(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Select)
    {
        char info[8];
        menu.GetItem(item, info, sizeof(info));
        int zc = StringToInt(info);
        if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
        {
            zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        }
        StartPendingMutiny(client, zc);
    }
    return 0;
}

void StartPendingMutiny(int client, int zombieClass)
{
    if (!Mutiny_IsValidHuman(client) || g_bPendingTurn[client]) return;

    char deny[128];
    if (!Mutiny_CanTurn(client, MutinyReason_Voluntary, zombieClass, deny, sizeof(deny), true, false))
    {
        Mutiny_PrintToChatTag(client, "%s", deny);
        return;
    }

    float delay = g_cvDelay.FloatValue;
    if (delay <= 0.1)
    {
        ExecuteTurn(client, zombieClass);
        return;
    }

    g_bPendingTurn[client]  = true;
    g_iPendingClass[client] = zombieClass;

    // Broadcast pre-mutiny warning ("即将变为感染者") via Core -> Announcer
    Mutiny_NotifyPreMutiny(client, MutinyReason_Voluntary, zombieClass, delay);

    char zName[32];
    Mutiny_GetZombieName(zombieClass, zName, sizeof(zName));
    Mutiny_PrintHintText(client, "%t", "Vol_CountdownHint", RoundToCeil(delay), zName);

    delete g_hDelayTimer[client];
    g_hDelayTimer[client] = CreateTimer(delay, Timer_CompleteTurn, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_CompleteTurn(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Stop;
    }
    g_hDelayTimer[client] = null;

    if (!g_bPendingTurn[client])
    {
        return Plugin_Stop;
    }

    int zc = g_iPendingClass[client];
    g_bPendingTurn[client] = false;
    g_iPendingClass[client] = 0;

    if (!Mutiny_IsCoreAvailable() || Mutiny_IsInSafeRoomBlockZone() || !IsPlayerAlive(client))
    {
        Mutiny_PrintToChatTag(client, "%t", "Vol_CancelledSafeOrDead");
        return Plugin_Stop;
    }

    ExecuteTurn(client, zc);
    return Plugin_Stop;
}

void ExecuteTurn(int client, int zombieClass)
{
    bool ok = Mutiny_RequestTurn(
        client,
        MutinyReason_Voluntary,
        MutinySpawn_Ghost,
        zombieClass,
        g_cvDuration.FloatValue,
        0,
        true,
        false,
        g_cvMaxSpawns.IntValue
    );
    if (ok)
    {
        g_fNextUse[client] = GetGameTime() + g_cvModuleCooldown.FloatValue;
    }
}

void CancelPending(int client, bool notifyClient)
{
    delete g_hDelayTimer[client];
    if (g_bPendingTurn[client] && notifyClient && Mutiny_IsValidHuman(client))
    {
        Mutiny_PrintHintText(client, "%t", "Vol_CountdownCancelledHint");
    }
    g_bPendingTurn[client] = false;
    g_iPendingClass[client] = 0;
}

void ClearAllPending()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        CancelPending(i, false);
    }
}

int ParseZombieClassArg(const char[] arg)
{
    if (StrContains(arg, "smo", false) == 0) return MUTINY_ZC_SMOKER;
    if (StrContains(arg, "boo", false) == 0) return MUTINY_ZC_BOOMER;
    if (StrContains(arg, "hun", false) == 0) return MUTINY_ZC_HUNTER;
    if (StrContains(arg, "spi", false) == 0) return MUTINY_ZC_SPITTER;
    if (StrContains(arg, "joc", false) == 0) return MUTINY_ZC_JOCKEY;
    if (StrContains(arg, "cha", false) == 0) return MUTINY_ZC_CHARGER;
    return 0;
}
