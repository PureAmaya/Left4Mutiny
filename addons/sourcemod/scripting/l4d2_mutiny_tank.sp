#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <l4d2_mutiny>

public Plugin myinfo =
{
    name        = "Left4Mutiny - Tank Takeover",
    author      = "早八时睡觉的你",
    description = "接管坦克模块：默认随机分配给生还者玩家控制，支持 !mpasstank 打开转交菜单（指定玩家 / 随机玩家 / 交给 AI）",
    version     = L4D2_MUTINY_VERSION,
    url         = "https://github.com/PureAmaya/Left4Mutiny"
};

#define SOUND_TANK_WARN "ui/menu_countdown.wav"

ConVar g_cvEnable;
ConVar g_cvAssignMode;
ConVar g_cvOfferDuration;
ConVar g_cvTankDuration;
ConVar g_cvTankFrustTime;
ConVar g_cvMinHpPct;
ConVar g_cvAllowPass;
ConVar g_cvAllowReturnAI;
ConVar g_cvAutoPromptMenu;
ConVar g_cvSkipScripted;
ConVar g_cvWarnEnable;
ConVar g_cvWarnDelay;
ConVar g_cvWarnSound;
ConVar g_cvWarnAIOnly;
ConVar g_cvWarnShowPlayer;

int    g_iOfferTankUserId = 0;
bool   g_bOfferOpen = false;
int    g_iTankPlayedCount[MAXPLAYERS + 1];
float  g_fTankLastHitTime[MAXPLAYERS + 1];
int    g_iTankWarnedStage[MAXPLAYERS + 1];
Handle g_hOfferTimer = null;
Handle g_hAssignDelayTimer[MAXPLAYERS + 1];
Handle g_hFrustTimer = null;

// Guard to prevent re-triggering auto-assign when a Tank is intentionally handed back to AI
bool   g_bSuppressNextTankSpawn = false;
float  g_fSuppressUntil = 0.0;

public void OnPluginStart()
{
    LoadTranslations("l4d2_mutiny.phrases");

    g_cvEnable        = CreateConVar("l4d2_mutiny_tank_enable", "1", "是否启用接管坦克模块", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvAssignMode    = CreateConVar("l4d2_mutiny_tank_assign_mode", "0", "坦克分配方式 (0=刷出后自动随机分配给一名生还者[默认], 1=弹窗抢答申请制)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvOfferDuration = CreateConVar("l4d2_mutiny_tank_offer_time", "12.0", "抢答模式下开放申请的窗口时长(秒)", FCVAR_NOTIFY, true, 3.0, true, 30.0);
    g_cvTankDuration  = CreateConVar("l4d2_mutiny_tank_duration", "0.0", "玩家控制坦克的最长秒数 (0=直到坦克死亡或主动交还；超时将交还AI并恢复数值)", FCVAR_NOTIFY, true, 0.0, true, 300.0);
    g_cvTankFrustTime = CreateConVar("l4d2_mutiny_tank_frust_time", "20.0", "类似对抗控制权机制：玩家控制坦克超过多少秒未攻击到任何生还者时自动交还给AI (0=关闭)", FCVAR_NOTIFY, true, 0.0, true, 120.0);
    g_cvMinHpPct      = CreateConVar("l4d2_mutiny_tank_min_hp_pct", "0.20", "坦克剩余血量低于此比例时不再允许自动分配或转交 (0.0-0.9)", FCVAR_NOTIFY, true, 0.0, true, 0.9);
    g_cvAllowPass      = CreateConVar("l4d2_mutiny_tank_allow_pass", "1", "是否允许控制坦克的玩家通过 !mpasstank 转交给其他生还者（指定/随机）", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvAllowReturnAI  = CreateConVar("l4d2_mutiny_tank_allow_return_ai", "1", "是否允许控制坦克的玩家通过 !mpasstank 将坦克交给 AI", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvAutoPromptMenu = CreateConVar("l4d2_mutiny_tank_auto_menu", "0", "玩家变成坦克后是否自动弹出转交/交还AI控制菜单与指令提示 (0=仅聊天与提示栏提醒[默认], 1=自动弹出菜单)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvSkipScripted   = CreateConVar("l4d2_mutiny_tank_skip_scripted", "1", "检测到第三方图剧情/命名/带挂载道具/自定义模型 Boss 坦克时是否跳过玩家接管，保留AI控制以防通关道具不掉落 (0=关闭, 1=开启[默认])", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvWarnEnable     = CreateConVar("l4d2_mutiny_tank_warn_enable", "1", "坦克即将出现时是否像对抗模式一样向全房发出预警提示 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvWarnDelay      = CreateConVar("l4d2_mutiny_tank_warn_delay", "3.0", "坦克预警后延迟多少秒正式交由玩家接管 (0.0=立即接管, 默认3.0秒给全队心理准备)", FCVAR_NOTIFY, true, 0.0, true, 15.0);
    g_cvWarnSound      = CreateConVar("l4d2_mutiny_tank_warn_sound", "0", "坦克预警时是否播放警示音效 (0=静音[默认], 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvWarnAIOnly     = CreateConVar("l4d2_mutiny_tank_warn_ai_only", "0", "人数不足或无人接管(纯AI坦克)时是否也发出坦克来袭预警 (0=仅玩家接管时预警[默认], 1=所有坦克均预警)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvWarnShowPlayer = CreateConVar("l4d2_mutiny_tank_warn_show_player", "1", "预警时是否像对抗模式一样提前播报即将驾驶坦克的玩家名 (0=不剧透, 1=播报玩家名)", FCVAR_NOTIFY, true, 0.0, true, 1.0);

    AutoExecConfig(true, "l4d2_mutiny_tank");

    RegConsoleCmd("sm_mtank",     Cmd_TankMenuOrApply, "控制坦克时打开转交菜单，或申请接管坦克");
    RegConsoleCmd("sm_mpasstank", Cmd_PassTankMenu,    "打开坦克转交菜单（指定玩家 / 随机玩家 / 交给 AI）");

    HookEvent("tank_spawn",           Event_TankSpawn);
    HookEvent("player_hurt",          Event_TankAttackHit);
    HookEvent("player_incapacitated", Event_TankAttackHit);
    HookEvent("round_start",          Event_ResetAll, EventHookMode_PostNoCopy);
    HookEvent("round_end",      Event_ResetAll, EventHookMode_PostNoCopy);
    HookEvent("mission_lost",   Event_ResetAll, EventHookMode_PostNoCopy);
    HookEvent("map_transition", Event_ResetAll, EventHookMode_PostNoCopy);
}

public void OnMapStart()
{
    PrecacheSound(SOUND_TANK_WARN, true);
}

public void OnPluginEnd()
{
    CloseOffer();
    ClearAllAssignDelayTimers();
    delete g_hFrustTimer;
}

public void OnMapEnd()
{
    CloseOffer();
    ClearAllAssignDelayTimers();
    delete g_hFrustTimer;
    g_bSuppressNextTankSpawn = false;
    g_fSuppressUntil = 0.0;
}

public void Mutiny_OnEnableChanged(bool enabled)
{
    if (!enabled)
    {
        CloseOffer();
        ClearAllAssignDelayTimers();
        delete g_hFrustTimer;
    }
}

void ClearAllAssignDelayTimers()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        delete g_hAssignDelayTimer[i];
    }
}

int GetPendingTankAssignCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_hAssignDelayTimer[i] != null)
        {
            count++;
        }
    }
    return count;
}

int GetActiveHumanTankCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (Mutiny_IsValidHuman(i) && Mutiny_IsMutinied(i) && Mutiny_GetReason(i) == MutinyReason_TankTakeOver)
        {
            count++;
        }
    }
    return count;
}

public void Mutiny_OnStartPost(int client, MutinyReason reason, int zombieClass, float duration)
{
    if (!g_cvEnable.BoolValue || zombieClass != MUTINY_ZC_TANK || !Mutiny_IsValidHuman(client))
    {
        return;
    }

    // Initialize Versus-style Tank frustration timer (reset whenever Tank damages a survivor)
    g_fTankLastHitTime[client] = GetGameTime() + 0.60;
    g_iTankWarnedStage[client] = 0;
    if (g_cvTankFrustTime.FloatValue > 0.0 && g_hFrustTimer == null)
    {
        g_hFrustTimer = CreateTimer(1.0, Timer_TankFrustrationTick, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
    }

    if (!g_cvAllowPass.BoolValue && !g_cvAllowReturnAI.BoolValue)
    {
        return;
    }
    // Wait 0.60s so Core finishes Team 3 takeover & HUD switch before showing Tank control prompt
    CreateTimer(0.60, Timer_ShowTankControlPrompt, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

public void Event_TankAttackHit(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvEnable.BoolValue || g_cvTankFrustTime.FloatValue <= 0.0)
    {
        return;
    }
    int victim = GetClientOfUserId(event.GetInt("userid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));
    if (!Mutiny_IsValidClient(victim) || GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR)
    {
        return;
    }
    if (IsClientControllingTank(attacker))
    {
        g_fTankLastHitTime[attacker] = GetGameTime();
        g_iTankWarnedStage[attacker] = 0;
    }
}

public Action Timer_TankFrustrationTick(Handle timer)
{
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue)
    {
        g_hFrustTimer = null;
        return Plugin_Stop;
    }

    float frustLimit = g_cvTankFrustTime.FloatValue;
    if (frustLimit <= 0.0)
    {
        g_hFrustTimer = null;
        return Plugin_Stop;
    }

    float now = GetGameTime();
    int activeTanks = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientControllingTank(i))
        {
            continue;
        }
        activeTanks++;

        if (g_fTankLastHitTime[i] <= 0.0)
        {
            g_fTankLastHitTime[i] = now;
            continue;
        }

        float elapsed = now - g_fTankLastHitTime[i];
        float remain = frustLimit - elapsed;

        if (remain <= 0.0)
        {
            g_fTankLastHitTime[i] = 0.0;
            g_iTankWarnedStage[i] = 0;
            ExecuteReturnTankToAIWithReason(i, true);
            continue;
        }

        if (remain <= 5.0)
        {
            PrintCenterText(i, "坦克控制权即将丢失: %d 秒 (攻击生还者可重置)", RoundToCeil(remain));
        }
        else if (remain <= 10.0 && g_iTankWarnedStage[i] == 0)
        {
            g_iTankWarnedStage[i] = 1;
            PrintHintText(i, "警告：请尽快攻击生还者！还有 %.0f 秒未命中将自动交还坦克给 AI！", remain);
        }
    }

    if (activeTanks == 0)
    {
        g_hFrustTimer = null;
        return Plugin_Stop;
    }
    return Plugin_Continue;
}

public Action Timer_ShowTankControlPrompt(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!IsClientControllingTank(client))
    {
        return Plugin_Stop;
    }

    PrintToChat(client, "%T 你正在控制 \x03Tank\x01！输入 \x04!mpasstank\x01 可转交给队友或交给 AI。", "Tag", client);
    PrintHintText(client, "你正在控制 Tank！输入 !mpasstank 可转交队友或交给 AI");

    if (g_cvAutoPromptMenu.BoolValue)
    {
        ShowTankControlMenu(client, 5, true);
    }
    return Plugin_Stop;
}

public void OnClientDisconnect(int client)
{
    delete g_hAssignDelayTimer[client];
    g_iTankPlayedCount[client] = 0;
    g_fTankLastHitTime[client] = 0.0;
    g_iTankWarnedStage[client] = 0;
}

public void Event_ResetAll(Event event, const char[] name, bool dontBroadcast)
{
    CloseOffer();
    ClearAllAssignDelayTimers();
    delete g_hFrustTimer;
    g_bSuppressNextTankSpawn = false;
    g_fSuppressUntil = 0.0;
    for (int i = 1; i <= MaxClients; i++)
    {
        g_iTankPlayedCount[i] = 0;
        g_fTankLastHitTime[i] = 0.0;
        g_iTankWarnedStage[i] = 0;
    }
}

public void Event_TankSpawn(Event event, const char[] name, bool dontBroadcast)
{
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue) return;

    // Ignore AI tank spawns caused by a player intentionally returning Tank to AI or passing it
    if (g_bSuppressNextTankSpawn && GetGameTime() <= g_fSuppressUntil)
    {
        g_bSuppressNextTankSpawn = false;
        return;
    }

    int tankUserId = event.GetInt("userid");
    int tank = GetClientOfUserId(tankUserId);
    if (!Mutiny_IsValidClient(tank) || !IsFakeClient(tank))
    {
        return;
    }

    CreateTimer(0.25, Timer_HandleNewAITank, tankUserId, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_HandleNewAITank(Handle timer, any tankUserId)
{
    int tank = GetClientOfUserId(tankUserId);
    if (!IsValidOfferTank(tank))
    {
        if (g_cvWarnEnable.BoolValue && g_cvWarnAIOnly.BoolValue && Mutiny_IsValidClient(tank) && IsFakeClient(tank)
            && GetClientTeam(tank) == MUTINY_TEAM_INFECTED && IsPlayerAlive(tank)
            && GetEntProp(tank, Prop_Send, "m_zombieClass") == MUTINY_ZC_TANK)
        {
            BroadcastTankIncomingWarning(0, 0.0);
        }
        return Plugin_Stop;
    }
    if (Mutiny_IsTargetBotReserved(tank))
    {
        return Plugin_Stop;
    }

    ConVar cvTankMaxActive = FindConVar("l4d2_mutiny_tank_max_active");
    int maxTanks = (cvTankMaxActive != null) ? cvTankMaxActive.IntValue : 1;
    if (maxTanks <= 0)
    {
        if (g_cvWarnEnable.BoolValue && g_cvWarnAIOnly.BoolValue)
        {
            BroadcastTankIncomingWarning(0, 0.0);
        }
        return Plugin_Stop;
    }

    ConVar cvTankBypass = FindConVar("l4d2_mutiny_tank_bypass_slot_limit");
    bool tankBypassSlots = (cvTankBypass != null && cvTankBypass.BoolValue);
    bool canAssignHuman = (!Mutiny_IsInSafeRoomBlockZone() && (tankBypassSlots || Mutiny_GetActiveCount() < Mutiny_GetMaxActiveSlots()));

    // Mode 0 (Default): Automatically assign Tank to a random eligible human survivor
    if (g_cvAssignMode.IntValue == 0)
    {
        // Enforce tank_max_active across both active Tanks and pending warning-delay assignments
        if (GetActiveHumanTankCount() + GetPendingTankAssignCount() >= maxTanks)
        {
            if (g_cvWarnEnable.BoolValue && g_cvWarnAIOnly.BoolValue)
            {
                BroadcastTankIncomingWarning(0, 0.0);
            }
            return Plugin_Stop;
        }
        int chosen = canAssignHuman ? PickRandomEligibleSurvivor(0) : 0;
        if (chosen > 0)
        {
            float warnDelay = g_cvWarnDelay.FloatValue;
            if (g_cvWarnEnable.BoolValue)
            {
                BroadcastTankIncomingWarning(chosen, warnDelay);
            }
            if (warnDelay > 0.15)
            {
                delete g_hAssignDelayTimer[chosen];
                DataPack dp = new DataPack();
                dp.WriteCell(chosen);
                dp.WriteCell(GetClientUserId(chosen));
                dp.WriteCell(tankUserId);
                g_hAssignDelayTimer[chosen] = CreateTimer(warnDelay, Timer_DelayedAssignTank, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
            }
            else
            {
                AssignTankToClient(chosen, tank, false);
            }
        }
        else if (g_cvWarnEnable.BoolValue && g_cvWarnAIOnly.BoolValue)
        {
            BroadcastTankIncomingWarning(0, 0.0);
        }
        return Plugin_Stop;
    }

    // Mode 1: Optional FCFS offer menu
    if (!canAssignHuman)
    {
        if (g_cvWarnEnable.BoolValue && g_cvWarnAIOnly.BoolValue)
        {
            BroadcastTankIncomingWarning(0, 0.0);
        }
        return Plugin_Stop;
    }

    CloseOffer();
    g_iOfferTankUserId = tankUserId;
    g_bOfferOpen = true;

    int eligibleCount = 0;
    char deny[64];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;
        if (!Mutiny_CanTurn(i, MutinyReason_TankTakeOver, MUTINY_ZC_TANK, deny, sizeof(deny), false, false))
        {
            continue;
        }
        eligibleCount++;
        ShowTankOfferMenu(i);
    }

    if (eligibleCount == 0)
    {
        CloseOffer();
        if (g_cvWarnEnable.BoolValue && g_cvWarnAIOnly.BoolValue)
        {
            BroadcastTankIncomingWarning(0, 0.0);
        }
        return Plugin_Stop;
    }

    if (g_cvWarnEnable.BoolValue)
    {
        BroadcastTankIncomingWarning(0, 0.0);
    }
    PrintToChatAll("%T 场上出现了一只 \x03Tank\x01！输入 \x04!mtank\x01 申请接管！", "Tag", LANG_SERVER);
    g_hOfferTimer = CreateTimer(g_cvOfferDuration.FloatValue, Timer_OfferExpired, _, TIMER_FLAG_NO_MAPCHANGE);
    return Plugin_Stop;
}

public Action Timer_DelayedAssignTank(Handle timer, DataPack dp)
{
    dp.Reset();
    int origSlot = dp.ReadCell();
    int chosenUid = dp.ReadCell();
    int tankUid = dp.ReadCell();

    if (origSlot > 0 && origSlot <= MaxClients && g_hAssignDelayTimer[origSlot] == timer)
    {
        g_hAssignDelayTimer[origSlot] = null;
    }

    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue)
    {
        return Plugin_Stop;
    }

    int tank = GetClientOfUserId(tankUid);
    if (!IsValidOfferTank(tank))
    {
        return Plugin_Stop;
    }

    int chosen = GetClientOfUserId(chosenUid);
    if (!Mutiny_IsValidHuman(chosen) || GetClientTeam(chosen) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(chosen)
        || Mutiny_IsMutinied(chosen) || !Mutiny_GetClientTankOptIn(chosen))
    {
        chosen = PickRandomEligibleSurvivor(0);
    }

    if (chosen > 0)
    {
        AssignTankToClient(chosen, tank, false);
    }
    return Plugin_Stop;
}

void BroadcastTankIncomingWarning(int upcomingPlayer, float delaySecs)
{
    if (upcomingPlayer > 0 && Mutiny_IsValidHuman(upcomingPlayer) && g_cvWarnShowPlayer.BoolValue)
    {
        int secs = RoundToCeil(delaySecs);
        if (secs > 0)
        {
            PrintToChatAll("%T \x03[警告] Tank 来袭！\x01 \x05%N\x01 将在 \x04%d 秒后\x01成为 \x03Tank\x01，全员注意迎战！", "Tag", LANG_SERVER, upcomingPlayer, secs);
            PrintCenterTextAll("[警告] Tank 来袭！%N 将在 %d 秒后成为 Tank！", upcomingPlayer, secs);
            PrintHintTextToAll("[警告] Tank 即将到来！%N 即将变身为 Tank (%d秒)...", upcomingPlayer, secs);
        }
        else
        {
            PrintToChatAll("%T \x03[警告] Tank 来袭！\x01 \x05%N\x01 即将驾驶 \x03Tank\x01 登场，全员注意迎战！", "Tag", LANG_SERVER, upcomingPlayer);
            PrintCenterTextAll("[警告] Tank 来袭！%N 即将成为 Tank！", upcomingPlayer);
            PrintHintTextToAll("[警告] Tank 即将到来！%N 即将变身为 Tank！", upcomingPlayer);
        }
    }
    else
    {
        PrintToChatAll("%T \x03[警告] Tank 来袭！\x01 前方检测到 \x03Tank\x01 正在接近，全员做好战斗准备！", "Tag", LANG_SERVER);
        PrintCenterTextAll("[警告] Tank 来袭！全员做好战斗准备！");
        PrintHintTextToAll("[警告] 前方出现 Tank，注意走位与集火！");
    }

    if (g_cvWarnSound.BoolValue)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (Mutiny_IsValidHuman(i))
            {
                EmitSoundToClient(i, SOUND_TANK_WARN);
            }
        }
    }
}

// ============================================================================
// Commands: !mtank / !mpasstank
// ============================================================================
public Action Cmd_TankMenuOrApply(int client, int args)
{
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue)
    {
        PrintToChat(client, "%T 接管坦克功能当前已关闭。", "Tag", client);
        return Plugin_Handled;
    }

    // If caller is currently controlling a Tank, show Tank transfer menu
    if (IsClientControllingTank(client))
    {
        if (!g_cvAllowPass.BoolValue && !g_cvAllowReturnAI.BoolValue)
        {
            PrintToChat(client, "%T 当前未开启坦克转交功能。", "Tag", client);
            return Plugin_Handled;
        }
        ShowTankControlMenu(client, 20, false);
        return Plugin_Handled;
    }

    // Otherwise, handle FCFS apply if an offer is open
    if (g_bOfferOpen)
    {
        int tank = GetClientOfUserId(g_iOfferTankUserId);
        if (IsValidOfferTank(tank))
        {
            AssignTankToClient(client, tank, false);
        }
        else
        {
            PrintToChat(client, "%T 这只坦克已无法接管。", "Tag", client);
            CloseOffer();
        }
        return Plugin_Handled;
    }

    PrintToChat(client, "%T 当前没有可操作的坦克（控制坦克时可输入 !mpasstank 转交队友或交给 AI）。", "Tag", client);
    return Plugin_Handled;
}

public Action Cmd_PassTankMenu(int client, int args)
{
    if (!Mutiny_IsValidHuman(client)) return Plugin_Handled;
    if (!Mutiny_IsCoreAvailable() || !g_cvEnable.BoolValue)
    {
        PrintToChat(client, "%T 接管坦克功能当前已关闭。", "Tag", client);
        return Plugin_Handled;
    }
    if (!g_cvAllowPass.BoolValue && !g_cvAllowReturnAI.BoolValue)
    {
        PrintToChat(client, "%T 当前未开启坦克转交功能。", "Tag", client);
        return Plugin_Handled;
    }
    if (!IsClientControllingTank(client))
    {
        PrintToChat(client, "%T 只有正在控制 Tank 的玩家才能使用 !mpasstank。", "Tag", client);
        return Plugin_Handled;
    }

    ShowTankControlMenu(client, 20, false);
    return Plugin_Handled;
}

// ============================================================================
// Tank Control Menu & Transfer / Hand-to-AI Execution
// ============================================================================
void ShowTankControlMenu(int client, int displayTime = 20, bool isAutoPopup = false)
{
    if (!g_cvAllowPass.BoolValue && !g_cvAllowReturnAI.BoolValue)
    {
        return;
    }

    Menu menu = new Menu(MenuHandler_TankControl);
    if (isAutoPopup)
    {
        menu.SetTitle("你已成为 Tank！请选择转交方式（%d秒无操作自动关闭）：", displayTime);
    }
    else
    {
        menu.SetTitle("Tank 控制权转交（!mpasstank）：");
    }

    if (g_cvAllowPass.BoolValue)
    {
        menu.AddItem("pass_pick",   "指定玩家 — 选择一名队友转交");
        menu.AddItem("pass_random", "随机玩家 — 随机转交给一名队友");
    }
    if (g_cvAllowReturnAI.BoolValue)
    {
        menu.AddItem("ai", "交给 AI — 交还给 AI 并返回幸存者");
    }
    menu.AddItem("keep", "继续驾驶 — 关闭菜单");
    menu.ExitButton = true;
    menu.Display(client, displayTime);
}

public int MenuHandler_TankControl(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Select)
    {
        if (!IsClientControllingTank(client)) return 0;
        char info[16];
        menu.GetItem(item, info, sizeof(info));
        if (StrEqual(info, "pass_pick"))
        {
            if (!g_cvAllowPass.BoolValue) return 0;
            if (!IsTankHpAboveMinPassPct(client))
            {
                PrintToChat(client, "%T 当前 Tank 血量过低，无法转交给队友（可输入 !mpasstank 选择交给 AI）。", "Tag", client);
                return 0;
            }
            if (Mutiny_IsInSafeRoomBlockZone())
            {
                PrintToChat(client, "%T 队伍已接近终点安全屋，无法转交给队友（可输入 !mpasstank 选择交给 AI）。", "Tag", client);
                return 0;
            }
            RequestFrame(Frame_OpenPassTankPickMenu, GetClientUserId(client));
        }
        else if (StrEqual(info, "pass_random"))
        {
            if (!g_cvAllowPass.BoolValue) return 0;
            ExecutePassTankToRandomSurvivor(client);
        }
        else if (StrEqual(info, "ai"))
        {
            if (!g_cvAllowReturnAI.BoolValue) return 0;
            ExecuteReturnTankToAI(client);
        }
    }
    return 0;
}

public void Frame_OpenTankControlMenu(any userid)
{
    int client = GetClientOfUserId(userid);
    if (IsClientControllingTank(client))
    {
        ShowTankControlMenu(client, 20, false);
    }
}

public void Frame_OpenPassTankPickMenu(any userid)
{
    int client = GetClientOfUserId(userid);
    if (IsClientControllingTank(client))
    {
        ShowPassTankPickMenu(client);
    }
}

void ShowPassTankPickMenu(int client)
{
    Menu menu = new Menu(MenuHandler_PassTankPick);
    menu.SetTitle("选择要转让坦克的生还者玩家：");

    int added = 0;
    char uidStr[16], label[64];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == client || !Mutiny_IsValidHuman(i)) continue;
        if (GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i)) continue;
        if (GetEntProp(i, Prop_Send, "m_isIncapacitated") == 1 || GetEntProp(i, Prop_Send, "m_isHangingFromLedge") == 1) continue;
        if (Mutiny_IsMutinied(i) || !Mutiny_GetClientTankOptIn(i) || g_hAssignDelayTimer[i] != null) continue;
        if (Mutiny_GetRemainingCooldown(i) > 0.0) continue;

        IntToString(GetClientUserId(i), uidStr, sizeof(uidStr));
        FormatEx(label, sizeof(label), "%N", i);
        menu.AddItem(uidStr, label);
        added++;
    }

    if (added == 0)
    {
        delete menu;
        PrintToChat(client, "%T 当前没有其他可转交的队友（可输入 !mpasstank 选择交给 AI）。", "Tag", client);
        return;
    }

    menu.ExitBackButton = true;
    menu.ExitButton = true;
    menu.Display(client, 15);
}

public int MenuHandler_PassTankPick(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && IsClientControllingTank(client))
    {
        RequestFrame(Frame_OpenTankControlMenu, GetClientUserId(client));
    }
    else if (action == MenuAction_Select && IsClientControllingTank(client))
    {
        char uidStr[16];
        menu.GetItem(item, uidStr, sizeof(uidStr));
        int target = GetClientOfUserId(StringToInt(uidStr));
        if (!Mutiny_IsValidHuman(target) || GetClientTeam(target) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(target)
            || GetEntProp(target, Prop_Send, "m_isIncapacitated") == 1 || GetEntProp(target, Prop_Send, "m_isHangingFromLedge") == 1
            || Mutiny_IsMutinied(target) || !Mutiny_GetClientTankOptIn(target) || g_hAssignDelayTimer[target] != null
            || Mutiny_GetRemainingCooldown(target) > 0.0 || Mutiny_IsInSafeRoomBlockZone()
            || !IsTankHpAboveMinPassPct(client))
        {
            PrintToChat(client, "%T 当前无法转交给该玩家，请重新选择或输入 !mpasstank 选择交给 AI。", "Tag", client);
            return 0;
        }
        ExecutePassTankToTarget(client, target);
    }
    return 0;
}

void ExecuteReturnTankToAI(int client)
{
    ExecuteReturnTankToAIWithReason(client, false);
}

void ExecuteReturnTankToAIWithReason(int client, bool isFrustrationTimeout)
{
    // Suppress auto-assign when AI takes over the handed-back Tank
    g_bSuppressNextTankSpawn = true;
    g_fSuppressUntil = GetGameTime() + 2.0;

    if (isFrustrationTimeout)
    {
        PrintToChatAll("%T \x05%N\x01 长时间未攻击到生还者，坦克控制权已自动交还给 \x03AI\x01！", "Tag", LANG_SERVER, client);
        PrintHintText(client, "你长时间未攻击生还者，坦克已自动交还给 AI，你已回归幸存者！");
    }
    else
    {
        PrintToChatAll("%T \x05%N\x01 放弃了坦克控制权，已将坦克交还给 \x03AI\x01！", "Tag", LANG_SERVER, client);
    }
    Mutiny_ForceReturn(client, MutinyReturn_TankHandToAI);
}

void ExecutePassTankToRandomSurvivor(int client)
{
    if (!IsTankHpAboveMinPassPct(client))
    {
        PrintToChat(client, "%T 当前 Tank 血量过低，无法转交给队友（可输入 !mpasstank 选择交给 AI）。", "Tag", client);
        return;
    }
    if (Mutiny_IsInSafeRoomBlockZone())
    {
        PrintToChat(client, "%T 队伍已接近终点安全屋，无法转交给队友（可输入 !mpasstank 选择交给 AI）。", "Tag", client);
        return;
    }

    int nextPlayer = PickRandomEligibleSurvivor(client);
    if (nextPlayer <= 0)
    {
        PrintToChat(client, "%T 当前没有其他可转交的队友（可输入 !mpasstank 选择交给 AI）。", "Tag", client);
        return;
    }

    ExecutePassTankToTarget(client, nextPlayer);
}

void ExecutePassTankToTarget(int client, int nextPlayer)
{
    float tankPos[3];
    GetClientAbsOrigin(client, tankPos);

    // Step 1: Suppress auto-assign, return current player to survivor (Tank temporarily hands to AI & restores orig HP)
    g_bSuppressNextTankSpawn = true;
    g_fSuppressUntil = GetGameTime() + 2.5;

    PrintToChatAll("%T \x05%N\x01 将 \x03Tank\x01 控制权转交给了 \x05%N\x01！", "Tag", LANG_SERVER, client, nextPlayer);
    Mutiny_ForceReturn(client, MutinyReturn_TankHandToAI);

    // Step 2: After AI Tank stabilizes and restores original maxHP (0.30s), hand it cleanly to nextPlayer
    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(nextPlayer));
    dp.WriteFloat(tankPos[0]);
    dp.WriteFloat(tankPos[1]);
    dp.WriteFloat(tankPos[2]);
    CreateTimer(0.30, Timer_CompleteTankPass, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

public Action Timer_CompleteTankPass(Handle timer, DataPack dp)
{
    dp.Reset();
    int nextUid = dp.ReadCell();
    float tankPos[3];
    tankPos[0] = dp.ReadFloat();
    tankPos[1] = dp.ReadFloat();
    tankPos[2] = dp.ReadFloat();

    int nextPlayer = GetClientOfUserId(nextUid);
    if (!Mutiny_IsValidHuman(nextPlayer) || GetClientTeam(nextPlayer) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(nextPlayer) || !Mutiny_GetClientTankOptIn(nextPlayer))
    {
        return Plugin_Stop;
    }

    int aiTank = FindNearestAliveAITank(tankPos, 500.0);
    if (aiTank > 0 && IsValidOfferTank(aiTank))
    {
        AssignTankToClient(nextPlayer, aiTank, true);
    }
    return Plugin_Stop;
}

// ============================================================================
// Helpers
// ============================================================================
int PickRandomEligibleSurvivor(int excludeClient)
{
    int candidates[MAXPLAYERS + 1];
    int count = 0;
    int minPlayed = 9999;

    // Respect Core's dynamic tank min players ConVar
    ConVar cvMinPlayers = FindConVar("l4d2_mutiny_tank_min_players");
    int minPlayers = (cvMinPlayers != null) ? cvMinPlayers.IntValue : 3;
    int effectiveHumans = Mutiny_GetEffectiveHumanCount();
    if (effectiveHumans < minPlayers)
    {
        return 0;
    }

    char deny[64];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == excludeClient || !Mutiny_IsValidHuman(i)) continue;
        if (GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i)) continue;
        if (GetEntProp(i, Prop_Send, "m_isIncapacitated") == 1 || GetEntProp(i, Prop_Send, "m_isHangingFromLedge") == 1) continue;
        if (Mutiny_IsMutinied(i) || !Mutiny_GetClientTankOptIn(i) || g_hAssignDelayTimer[i] != null) continue;
        if (Mutiny_GetRemainingCooldown(i) > 0.0) continue;

        if (excludeClient == 0)
        {
            if (!Mutiny_CanTurn(i, MutinyReason_TankTakeOver, MUTINY_ZC_TANK, deny, sizeof(deny), false, false))
            {
                continue;
            }
        }

        if (g_iTankPlayedCount[i] < minPlayed)
        {
            minPlayed = g_iTankPlayedCount[i];
            count = 0;
            candidates[count++] = i;
        }
        else if (g_iTankPlayedCount[i] == minPlayed)
        {
            candidates[count++] = i;
        }
    }

    if (count <= 0) return 0;
    return candidates[GetRandomInt(0, count - 1)];
}

void AssignTankToClient(int client, int tank, bool isPass)
{
    CloseOffer();
    bool ok = Mutiny_RequestTurn(
        client,
        MutinyReason_TankTakeOver,
        MutinySpawn_TakeOverBot,
        MUTINY_ZC_TANK,
        g_cvTankDuration.FloatValue,
        tank,
        true,
        false,
        1
    );
    if (ok)
    {
        g_iTankPlayedCount[client]++;
        if (isPass)
        {
            PrintHintText(client, "你接过了转交的 Tank！输入 !mpasstank 可转交队友或交给 AI");
        }
        else
        {
            PrintHintText(client, "你已被选中控制 Tank！输入 !mpasstank 可转交队友或交给 AI");
        }
    }
}

void ShowTankOfferMenu(int client)
{
    Menu menu = new Menu(MenuHandler_TankOffer);
    menu.SetTitle("场上出现了一只 Tank，是否申请接管？");
    menu.AddItem("yes", "[接管] 申请接管坦克！");
    menu.AddItem("no",  "不了，我专心当幸存者");
    menu.ExitButton = true;
    menu.Display(client, RoundToFloor(g_cvOfferDuration.FloatValue));
}

public int MenuHandler_TankOffer(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Select)
    {
        char info[8];
        menu.GetItem(item, info, sizeof(info));
        if (StrEqual(info, "yes") && g_bOfferOpen)
        {
            int tank = GetClientOfUserId(g_iOfferTankUserId);
            if (IsValidOfferTank(tank))
            {
                AssignTankToClient(client, tank, false);
            }
        }
    }
    return 0;
}

public Action Timer_OfferExpired(Handle timer)
{
    g_hOfferTimer = null;
    CloseOffer();
    return Plugin_Stop;
}

bool IsClientControllingTank(int client)
{
    if (!LibraryExists("l4d2_mutiny_core")) return false;
    if (!Mutiny_IsValidHuman(client) || !Mutiny_IsMutinied(client)) return false;
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client)) return false;
    return (GetEntProp(client, Prop_Send, "m_zombieClass") == MUTINY_ZC_TANK);
}

int FindNearestAliveAITank(const float origin[3], float maxDist)
{
    int best = 0;
    float bestDist = maxDist;
    float pos[3];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || !IsFakeClient(i) || GetClientTeam(i) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(i))
        {
            continue;
        }
        if (GetEntProp(i, Prop_Send, "m_zombieClass") != MUTINY_ZC_TANK || GetEntProp(i, Prop_Send, "m_isIncapacitated") == 1)
        {
            continue;
        }
        GetClientAbsOrigin(i, pos);
        float d = GetVectorDistance(pos, origin);
        if (d < bestDist)
        {
            bestDist = d;
            best = i;
        }
    }
    return best;
}

bool IsScriptedMapTank(int tank)
{
    // 1. Check Hammer targetname (normal Director AI Tanks always have empty m_iName)
    char targetName[64];
    targetName[0] = '\0';
    if (HasEntProp(tank, Prop_Data, "m_iName"))
    {
        GetEntPropString(tank, Prop_Data, "m_iName", targetName, sizeof(targetName));
        if (targetName[0] != '\0')
        {
            LogMessage("[Left4Mutiny] Skipping scripted/named map Tank ent=%d (targetname='%s') to preserve map triggers/item drops.", tank, targetName);
            return true;
        }
    }

    // 2. Check non-zero Hammer ID
    if (HasEntProp(tank, Prop_Data, "m_iHammerID") && GetEntProp(tank, Prop_Data, "m_iHammerID") != 0)
    {
        LogMessage("[Left4Mutiny] Skipping Hammer-placed map Tank ent=%d (hammerid=%d) to preserve map triggers/item drops.",
            tank, GetEntProp(tank, Prop_Data, "m_iHammerID"));
        return true;
    }

    // 3. Check custom non-Hulk Boss model
    char model[128];
    GetClientModel(tank, model, sizeof(model));
    if (model[0] != '\0' && StrContains(model, "hulk", false) == -1)
    {
        LogMessage("[Left4Mutiny] Skipping custom-model Boss Tank ent=%d (model='%s') to preserve map scripts/item drops.", tank, model);
        return true;
    }

    // 4. Check for non-standard map entities parented to this Tank (e.g. carried key/progression prop, relay, trigger, sprite)
    int maxEnts = GetMaxEntities();
    char cls[64];
    for (int ent = MaxClients + 1; ent < maxEnts; ent++)
    {
        if (!IsValidEntity(ent) || !HasEntProp(ent, Prop_Data, "m_hMoveParent"))
        {
            continue;
        }
        if (GetEntPropEnt(ent, Prop_Data, "m_hMoveParent") != tank)
        {
            continue;
        }
        GetEntityClassname(ent, cls, sizeof(cls));
        if (StrEqual(cls, "weapon_tank_claw", false)
            || StrContains(cls, "ability_", false) == 0
            || StrEqual(cls, "predicted_viewmodel", false)
            || StrEqual(cls, "tank_rock", false)
            || StrEqual(cls, "entityflame", false)
            || StrEqual(cls, "env_fire", false)
            || StrEqual(cls, "prop_dynamic_ornament", false))
        {
            continue;
        }
        LogMessage("[Left4Mutiny] Skipping Tank ent=%d carrying map-attached entity %d (%s) to preserve item drop.", tank, ent, cls);
        return true;
    }

    return false;
}

bool IsTankHpAboveMinPassPct(int tank)
{
    if (!Mutiny_IsValidClient(tank) || !IsPlayerAlive(tank)) return false;
    int curHp = GetClientHealth(tank);
    int maxHp = GetEntProp(tank, Prop_Data, "m_iMaxHealth");
    if (maxHp > 0 && (float(curHp) / float(maxHp)) < g_cvMinHpPct.FloatValue)
    {
        return false;
    }
    return true;
}

bool IsValidOfferTank(int tank)
{
    if (!Mutiny_IsValidClient(tank) || !IsFakeClient(tank)) return false;
    if (GetClientTeam(tank) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(tank)) return false;
    if (GetEntProp(tank, Prop_Send, "m_zombieClass") != MUTINY_ZC_TANK) return false;
    if (GetEntProp(tank, Prop_Send, "m_isIncapacitated") == 1) return false;
    if (g_cvSkipScripted.BoolValue && IsScriptedMapTank(tank)) return false;

    int curHp = GetClientHealth(tank);
    int maxHp = GetEntProp(tank, Prop_Data, "m_iMaxHealth");
    if (maxHp > 0 && (float(curHp) / float(maxHp)) < g_cvMinHpPct.FloatValue)
    {
        return false;
    }
    return true;
}

void CloseOffer()
{
    g_bOfferOpen = false;
    g_iOfferTankUserId = 0;
    delete g_hOfferTimer;
}
