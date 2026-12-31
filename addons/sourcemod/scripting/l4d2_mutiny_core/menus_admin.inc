// Left4Mutiny Core Submodule: Help, Preferences, Main Menu & Admin Controls

// ============================================================================
// Commands
// ============================================================================
public Action Cmd_MutinyHelp(int client, int args)
{
    // Server console or client console -> print complete structured text table
    if (client == 0 || GetCmdReplySource() == SM_REPLY_TO_CONSOLE)
    {
        PrintHelpToConsole(client);
        return Plugin_Handled;
    }

    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Handled;
    }

    PrintHelpToConsole(client);
    Mutiny_PrintToChatTag(client, "%t", "Help_Chat_Title");
    Mutiny_PrintToChat(client, "%t", "Help_Chat_Line1");
    Mutiny_PrintToChat(client, "%t", "Help_Chat_Line2");
    Mutiny_PrintToChat(client, "%t", "Help_Chat_Line3");
    Mutiny_PrintToChat(client, "%t", "Help_Chat_Line4");
    return Plugin_Handled;
}

void PrintHelpToConsole(int client)
{
    int lang = (client > 0) ? client : LANG_SERVER;
    int humans = GetEffectiveHumanCount();
    int active = GetOccupiedSlotCount();
    int maxSlots = GetMaxActiveSlots();

    char statusStr[24];
    FormatEx(statusStr, sizeof(statusStr), "%T", g_cvEnable.BoolValue ? "State_Enabled" : "State_Disabled", lang);

    PrintLineToConsoleOrServer(client, "============================================================");
    PrintLineToConsoleOrServer(client, " %T", "Help_Con_Title", lang);
    PrintLineToConsoleOrServer(client, " %T", "Help_Con_Status", lang, statusStr, humans, active, maxSlots);
    PrintLineToConsoleOrServer(client, "------------------------------------------------------------");
    PrintLineToConsoleOrServer(client, " %T", "Help_Con_MenuTip", lang);
    PrintLineToConsoleOrServer(client, " %T", "Help_Con_PlayerSec", lang);
    PrintLineToConsoleOrServer(client, "  !mmenu               : %T", "Help_Cmd_Menu", lang);
    PrintLineToConsoleOrServer(client, "  !mpref / !mutinyopt  : %T", "Help_Cmd_Pref", lang);
    PrintLineToConsoleOrServer(client, "  !mutiny / !mturn     : %T", "Help_Cmd_Mutiny", lang);
    PrintLineToConsoleOrServer(client, "  !mcancel             : %T", "Help_Cmd_Cancel", lang);
    PrintLineToConsoleOrServer(client, "  !mback               : %T", "Help_Cmd_Back", lang);
    PrintLineToConsoleOrServer(client, "  !mtank               : %T", "Help_Cmd_Tank", lang);
    PrintLineToConsoleOrServer(client, "  !mpasstank           : %T", "Help_Cmd_PassTank", lang);
    PrintLineToConsoleOrServer(client, "  !mrevenge            : %T", "Help_Cmd_Revenge", lang);
    PrintLineToConsoleOrServer(client, "  !mffstats / !mffrank : %T", "Help_Cmd_FFStats", lang);
    PrintLineToConsoleOrServer(client, "  !mblame [name]       : %T", "Help_Cmd_Blame", lang);
    PrintLineToConsoleOrServer(client, "  !mstats              : %T", "Help_Cmd_Stats", lang);
    PrintLineToConsoleOrServer(client, "  !mvotemutiny         : %T", "Help_Cmd_Vote", lang);
    PrintLineToConsoleOrServer(client, "  !mhelp               : %T", "Help_Cmd_Help", lang);
    PrintLineToConsoleOrServer(client, "------------------------------------------------------------");
    PrintLineToConsoleOrServer(client, " %T", "Help_Con_RulesSec", lang);
    PrintLineToConsoleOrServer(client, "  %T", "Help_Rule_1", lang,
        g_cvSIHpMult.FloatValue * 100.0, g_cvSIDmgMult.FloatValue * 100.0,
        g_cvTankHpMult.FloatValue * 100.0, g_cvTankDmgMult.FloatValue * 100.0);
    PrintLineToConsoleOrServer(client, "  %T", "Help_Rule_2", lang, g_cvMaxSpawns.IntValue);
    PrintLineToConsoleOrServer(client, "  %T", "Help_Rule_3", lang, g_cvTankMinPlayers.IntValue);
    PrintLineToConsoleOrServer(client, "  %T", "Help_Rule_4", lang);

    bool isAdmin = (client == 0 || CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG));
    if (isAdmin)
    {
        PrintLineToConsoleOrServer(client, "------------------------------------------------------------");
        PrintLineToConsoleOrServer(client, " %T", "Help_Con_AdminSec", lang);
        PrintLineToConsoleOrServer(client, "  !mforceturn <target> [class] : %T", "Help_Cmd_ForceTurn", lang);
        PrintLineToConsoleOrServer(client, "  !mforceback [target]         : %T", "Help_Cmd_ForceBack", lang);
        PrintLineToConsoleOrServer(client, "  !mtoggle [0|1]               : %T", "Help_Cmd_Toggle", lang);
        PrintLineToConsoleOrServer(client, "  !mreload                     : %T", "Help_Cmd_Reload", lang);
    }
    PrintLineToConsoleOrServer(client, "============================================================");
}

void PrintLineToConsoleOrServer(int client, const char[] fmt, any ...)
{
    char buf[256];
    VFormat(buf, sizeof(buf), fmt, 3);
    if (client == 0)
    {
        ReplyToCommand(client, "%s", buf);
    }
    else
    {
        PrintToConsole(client, "%s", buf);
    }
}

// ============================================================================
// Personal Preferences Menu (!mpref / !mutinyopt) - Persisted via ClientPrefs
// ============================================================================
public Action Cmd_OpenPrefMenu(int client, int args)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Handled;
    }
    ShowPrefMenu(client);
    return Plugin_Handled;
}

void ShowPrefMenu(int client)
{
    Menu menu = new Menu(MenuHandler_Pref);
    menu.SetTitle("%T", "Pref_Menu_Title", client);

    char st[16];
    FormatEx(st, sizeof(st), "%T", g_bOptIn[client] ? "State_On" : "State_Off", client);
    Mutiny_AddMenuItemT(menu, "si", client, "%t", "Pref_Menu_SI", st);

    FormatEx(st, sizeof(st), "%T", g_bOptInTank[client] ? "State_On" : "State_Off", client);
    Mutiny_AddMenuItemT(menu, "tank", client, "%t", "Pref_Menu_Tank", st);

    Mutiny_AddMenuItemT(menu, "back_mmenu", client, "%t", "Menu_BackMain");
    menu.ExitButton = true;
    menu.Display(client, 30);
}

public int MenuHandler_Pref(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Select && Mutiny_IsValidHuman(client))
    {
        char info[16];
        menu.GetItem(item, info, sizeof(info));

        if (StrEqual(info, "si"))
        {
            g_bOptIn[client] = !g_bOptIn[client];
            SaveClientOptInPreferences(client);
            char st[64];
            FormatEx(st, sizeof(st), "%T", g_bOptIn[client] ? "State_OnColorPlain" : "State_OffColorPlain", client);
            Mutiny_PrintToChatTag(client, "%t", "Pref_SI_Set", st);
            RequestFrame(Frame_OpenPrefMenu, GetClientUserId(client));
        }
        else if (StrEqual(info, "tank"))
        {
            g_bOptInTank[client] = !g_bOptInTank[client];
            SaveClientOptInPreferences(client);
            char st[64];
            FormatEx(st, sizeof(st), "%T", g_bOptInTank[client] ? "State_OnColorPlain" : "State_OffColorPlain", client);
            Mutiny_PrintToChatTag(client, "%t", "Pref_Tank_Set", st);
            RequestFrame(Frame_OpenPrefMenu, GetClientUserId(client));
        }
        else if (StrEqual(info, "back_mmenu"))
        {
            RequestFrame(Frame_OpenMainMenu, GetClientUserId(client));
        }
    }
    return 0;
}

// ============================================================================
// Quick Master Control Menu (!mmenu) + Admin Force Controls
// ============================================================================
public Action Cmd_OpenMainMenu(int client, int args)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Handled;
    }
    if (!IsCoreModeActive()
        && !(g_bChapterVotePaused && g_cvVoteEnable.BoolValue)
        && !CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG)
        && !CheckCommandAccess(client, "sm_mutiny_reload", ADMFLAG_CONFIG)
        && !CheckCommandAccess(client, "sm_mutiny_force_turn", ADMFLAG_SLAY)
        && !CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
    {
        char deny[128];
        GetModeDisabledReason(client, deny, sizeof(deny));
        Mutiny_PrintToChatTag(client, "%s", deny);
        return Plugin_Handled;
    }
    ShowMutinyMainMenu(client);
    return Plugin_Handled;
}

void ShowMutinyMainMenu(int client)
{
    Menu menu = new Menu(MenuHandler_MutinyMain);
    menu.SetTitle("%T", "MainMenu_Title", client);

    bool isMutinied = g_bIsMutinied[client];
    bool isTank = (isMutinied && GetClientTeam(client) == MUTINY_TEAM_INFECTED && IsPlayerAlive(client)
        && GetEntProp(client, Prop_Send, "m_zombieClass") == MUTINY_ZC_TANK);

    if (isTank)
    {
        Mutiny_AddMenuItemT(menu, "mpasstank", client, "%t", "MainMenu_PassTank");
        Mutiny_AddMenuItemT(menu, "back",      client, "%t", "MainMenu_Return");
    }
    else if (isMutinied)
    {
        Mutiny_AddMenuItemT(menu, "back",      client, "%t", "MainMenu_Return");
    }
    else if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        if (IsPlayerAlive(client))
        {
            Mutiny_AddMenuItemT(menu, "mutiny", client, "%t", "MainMenu_Voluntary");
            Mutiny_AddMenuItemT(menu, "cancel", client, "%t", "MainMenu_Cancel");
        }
        else
        {
            Mutiny_AddMenuItemT(menu, "revenge", client, "%t", "MainMenu_Revenge");
        }
    }

    char siSt[16], tkSt[16];
    FormatEx(siSt, sizeof(siSt), "%T", g_bOptIn[client] ? "State_ShortOn" : "State_ShortOff", client);
    FormatEx(tkSt, sizeof(tkSt), "%T", g_bOptInTank[client] ? "State_ShortOn" : "State_ShortOff", client);
    Mutiny_AddMenuItemT(menu, "pref", client, "%t", "MainMenu_Pref", siSt, tkSt);

    if (g_cvVoteEnable.BoolValue && g_cvEnable.BoolValue)
    {
        Mutiny_AddMenuItemT(menu, "vote_toggle", client, "%t", g_bChapterVotePaused ? "MainMenu_VoteResume" : "MainMenu_VotePause");
    }

    Mutiny_AddMenuItemT(menu, "blame_target", client, "%t", "MainMenu_BlameTarget");
    Mutiny_AddMenuItemT(menu, "mstats",       client, "%t", "MainMenu_Stats");
    Mutiny_AddMenuItemT(menu, "mffstats",     client, "%t", "MainMenu_FFStats");
    Mutiny_AddMenuItemT(menu, "blame",        client, "%t", "MainMenu_BlameList");
    Mutiny_AddMenuItemT(menu, "mhelp",        client, "%t", "MainMenu_Help");

    if (CheckCommandAccess(client, "sm_mutiny_force_turn", ADMFLAG_SLAY))
    {
        Mutiny_AddMenuItemT(menu, "admin_force_turn", client, "%t", "MainMenu_AdminForceTurn");
    }
    if (CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
    {
        Mutiny_AddMenuItemT(menu, "admin_recall_one", client, "%t", "MainMenu_AdminRecallOne");
        Mutiny_AddMenuItemT(menu, "admin_recall_all", client, "%t", "MainMenu_AdminRecallAll");
    }
    if (CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG))
    {
        char enSt[24];
        FormatEx(enSt, sizeof(enSt), "%T", g_cvEnable.BoolValue ? "State_Enabled" : "State_Disabled", client);
        Mutiny_AddMenuItemT(menu, "admin_toggle", client, "%t", "MainMenu_AdminToggle", enSt);
    }
    if (CheckCommandAccess(client, "sm_mutiny_reload", ADMFLAG_CONFIG))
    {
        Mutiny_AddMenuItemT(menu, "admin_reload", client, "%t", "MainMenu_AdminReload");
    }

    menu.ExitButton = true;
    menu.Display(client, 30);
}

public int MenuHandler_MutinyMain(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Select && Mutiny_IsValidHuman(client))
    {
        char info[32];
        menu.GetItem(item, info, sizeof(info));

        if (StrEqual(info, "mutiny"))
        {
            FakeClientCommand(client, "sm_mutiny");
        }
        else if (StrEqual(info, "cancel"))
        {
            FakeClientCommand(client, "sm_mcancel");
        }
        else if (StrEqual(info, "revenge"))
        {
            FakeClientCommand(client, "sm_mrevenge");
        }
        else if (StrEqual(info, "mpasstank"))
        {
            FakeClientCommand(client, "sm_mpasstank");
        }
        else if (StrEqual(info, "back"))
        {
            if (g_bIsMutinied[client])
            {
                ReturnClientToSurvivor(client, MutinyReturn_Manual);
            }
            else
            {
                Mutiny_PrintToChatTag(client, "%t", "Core_NotMutinied");
            }
        }
        else if (StrEqual(info, "pref"))
        {
            RequestFrame(Frame_OpenPrefMenu, GetClientUserId(client));
        }
        else if (StrEqual(info, "blame_target"))
        {
            RequestFrame(Frame_OpenBlameTargetMenu, GetClientUserId(client));
        }
        else if (StrEqual(info, "mstats"))
        {
            FakeClientCommand(client, "sm_mstats");
        }
        else if (StrEqual(info, "mffstats"))
        {
            FakeClientCommand(client, "sm_mffstats");
        }
        else if (StrEqual(info, "blame"))
        {
            FakeClientCommand(client, "sm_mblame");
        }
        else if (StrEqual(info, "vote_toggle"))
        {
            CreateTimer(0.1, Timer_StartVoteMutinyToggle, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
        }
        else if (StrEqual(info, "mhelp"))
        {
            FakeClientCommand(client, "sm_mhelp");
        }
        else if (StrEqual(info, "admin_force_turn"))
        {
            if (CheckCommandAccess(client, "sm_mutiny_force_turn", ADMFLAG_SLAY))
            {
                CreateTimer(0.1, Timer_OpenAdminPickPlayerMenu, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
            }
            else
            {
                Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            }
        }
        else if (StrEqual(info, "admin_recall_one"))
        {
            if (CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
            {
                CreateTimer(0.1, Timer_OpenAdminRecallOneMenu, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
            }
            else
            {
                Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            }
        }
        else if (StrEqual(info, "admin_recall_all"))
        {
            if (CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
            {
                int count = GetActiveMutinyCount();
                if (count <= 0)
                {
                    Mutiny_PrintToChatTag(client, "%t", "Admin_NoMutiniedPlayers");
                }
                else
                {
                    RecallAllMutinied(MutinyReturn_AdminForce, false);
                    Mutiny_PrintToChatAllTag("%t", "Admin_RecalledAll", client);
                }
            }
            else
            {
                Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            }
        }
        else if (StrEqual(info, "admin_toggle"))
        {
            if (CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG))
            {
                g_cvEnable.BoolValue = !g_cvEnable.BoolValue;
                RequestFrame(Frame_OpenMainMenu, GetClientUserId(client));
            }
            else
            {
                Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            }
        }
        else if (StrEqual(info, "admin_reload"))
        {
            if (CheckCommandAccess(client, "sm_mutiny_reload", ADMFLAG_CONFIG))
            {
                ExecuteAdminReloadAll(client);
            }
            else
            {
                Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            }
        }
    }
    return 0;
}

public void Frame_OpenMainMenu(any userid)
{
    int client = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(client))
    {
        ShowMutinyMainMenu(client);
    }
}

public void Frame_OpenPrefMenu(any userid)
{
    int client = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(client))
    {
        ShowPrefMenu(client);
    }
}

public void Frame_OpenBlameTargetMenu(any userid)
{
    int client = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(client))
    {
        ShowBlameTargetMenu(client);
    }
}

public Action Timer_OpenAdminPickPlayerMenu(Handle timer, any userid)
{
    int admin = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(admin))
    {
        ShowAdminPickPlayerMenu(admin);
    }
    return Plugin_Stop;
}

public Action Timer_OpenAdminRecallOneMenu(Handle timer, any userid)
{
    int admin = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(admin))
    {
        ShowAdminRecallOneMenu(admin);
    }
    return Plugin_Stop;
}

public void Frame_OpenAdminPickPlayerMenu(any userid)
{
    int admin = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(admin))
    {
        ShowAdminPickPlayerMenu(admin);
    }
}

public void Frame_OpenAdminRecallOneMenu(any userid)
{
    int admin = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(admin))
    {
        ShowAdminRecallOneMenu(admin);
    }
}

public void Frame_OpenAdminPickClassMenu(DataPack dp)
{
    dp.Reset();
    int adminUid = dp.ReadCell();
    int targetUid = dp.ReadCell();
    delete dp;

    int admin = GetClientOfUserId(adminUid);
    if (!Mutiny_IsValidHuman(admin))
    {
        return;
    }
    int target = GetClientOfUserId(targetUid);
    if (!Mutiny_IsValidHuman(target))
    {
        Mutiny_PrintToChatTag(admin, "%t", "Admin_TargetOffline");
        return;
    }
    ShowAdminPickClassMenu(admin, target);
}

void ShowBlameTargetMenu(int client)
{
    Menu menu = new Menu(MenuHandler_BlameTarget);
    menu.SetTitle("%T", "BlameTarget_Menu_Title", client);

    int added = 0;
    char uidStr[16], label[80], selfTag[24];
    FormatEx(selfTag, sizeof(selfTag), "%T", "Tag_Self", client);
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;
        IntToString(GetClientUserId(i), uidStr, sizeof(uidStr));
        FormatEx(label, sizeof(label), "%N%s", i, (i == client) ? selfTag : "");
        menu.AddItem(uidStr, label);
        added++;
    }

    if (added == 0)
    {
        delete menu;
        return;
    }
    menu.ExitButton = true;
    menu.Display(client, 25);
}

public int MenuHandler_BlameTarget(Menu menu, MenuAction action, int client, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && Mutiny_IsValidHuman(client))
    {
        RequestFrame(Frame_OpenMainMenu, GetClientUserId(client));
    }
    else if (action == MenuAction_Select && Mutiny_IsValidHuman(client))
    {
        char uidStr[16];
        menu.GetItem(item, uidStr, sizeof(uidStr));
        int targetUid = StringToInt(uidStr);
        FakeClientCommand(client, "sm_mblame #%d", targetUid);
    }
    return 0;
}

void ShowAdminRecallOneMenu(int admin)
{
    Menu menu = new Menu(MenuHandler_AdminRecallOne);
    menu.SetTitle("%T", "Admin_RecallMenu_Title", admin);

    int added = 0;
    char uidStr[16], label[80];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i]) continue;
        IntToString(GetClientUserId(i), uidStr, sizeof(uidStr));
        char zName[32];
        int zc = (GetClientTeam(i) == MUTINY_TEAM_INFECTED) ? GetEntProp(i, Prop_Send, "m_zombieClass") : g_iTargetClass[i];
        Mutiny_GetZombieName(zc, zName, sizeof(zName));
        FormatEx(label, sizeof(label), "%N (%s)", i, zName);
        menu.AddItem(uidStr, label);
        added++;
    }

    if (added == 0)
    {
        delete menu;
        Mutiny_PrintToChatTag(admin, "%t", "Admin_NoMutiniedPlayers");
        return;
    }

    menu.ExitButton = true;
    menu.Display(admin, 25);
}

public int MenuHandler_AdminRecallOne(Menu menu, MenuAction action, int admin, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && Mutiny_IsValidHuman(admin))
    {
        RequestFrame(Frame_OpenMainMenu, GetClientUserId(admin));
    }
    else if (action == MenuAction_Select && Mutiny_IsValidHuman(admin))
    {
        if (!CheckCommandAccess(admin, "sm_mutiny_force_back", ADMFLAG_SLAY))
        {
            Mutiny_PrintToChatTag(admin, "%t", "Admin_NoAccess");
            return 0;
        }
        char uidStr[16];
        menu.GetItem(item, uidStr, sizeof(uidStr));
        int target = GetClientOfUserId(StringToInt(uidStr));
        if (Mutiny_IsValidHuman(target) && g_bIsMutinied[target])
        {
            ReturnClientToSurvivor(target, MutinyReturn_AdminForce);
            Mutiny_PrintToChatAllTag("%t", "Admin_RecalledOne", admin, target);
        }
    }
    return 0;
}

void ShowAdminPickPlayerMenu(int admin)
{
    Menu menu = new Menu(MenuHandler_AdminPickPlayer);
    menu.SetTitle("%T", "Admin_PickPlayer_Title", admin);

    int added = 0;
    char uidStr[16], label[96], selfTag[24], stateTag[24];
    FormatEx(selfTag, sizeof(selfTag), "%T", "Tag_Self", admin);
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;
        int team = GetClientTeam(i);
        if (team != MUTINY_TEAM_SURVIVOR && team != MUTINY_TEAM_INFECTED) continue;

        IntToString(GetClientUserId(i), uidStr, sizeof(uidStr));
        if (team == MUTINY_TEAM_INFECTED)
        {
            FormatEx(stateTag, sizeof(stateTag), "%T", "State_Infected", admin);
        }
        else if (IsPlayerAlive(i))
        {
            FormatEx(stateTag, sizeof(stateTag), "%T", "State_Alive", admin);
        }
        else
        {
            FormatEx(stateTag, sizeof(stateTag), "%T", "State_Dead", admin);
        }
        FormatEx(label, sizeof(label), "%N%s (%s)", i, (i == admin) ? selfTag : "", stateTag);
        menu.AddItem(uidStr, label);
        added++;
    }

    if (added == 0)
    {
        delete menu;
        Mutiny_PrintToChatTag(admin, "%t", "Admin_NoSelectablePlayers");
        return;
    }

    Mutiny_AddMenuItemT(menu, "back_main", admin, "%t", "Menu_BackMain");
    menu.ExitButton = true;
    if (!menu.Display(admin, 30))
    {
        Mutiny_PrintToChatTag(admin, "%t", "Admin_MenuDisplayFailed");
    }
}

public int MenuHandler_AdminPickPlayer(Menu menu, MenuAction action, int admin, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Select && Mutiny_IsValidHuman(admin))
    {
        if (!CheckCommandAccess(admin, "sm_mutiny_force_turn", ADMFLAG_SLAY))
        {
            Mutiny_PrintToChatTag(admin, "%t", "Admin_NoAccess");
            return 0;
        }
        char uidStr[16];
        menu.GetItem(item, uidStr, sizeof(uidStr));
        if (StrEqual(uidStr, "back_main"))
        {
            ShowMutinyMainMenu(admin);
            return 0;
        }
        int targetUid = StringToInt(uidStr);
        int target = GetClientOfUserId(targetUid);
        if (!Mutiny_IsValidHuman(target))
        {
            Mutiny_PrintToChatTag(admin, "%t", "Admin_TargetOffline");
            return 0;
        }
        g_iAdminForceTargetUid[admin] = targetUid;
        DataPack dp = new DataPack();
        dp.WriteCell(GetClientUserId(admin));
        dp.WriteCell(targetUid);
        CreateTimer(0.1, Timer_OpenAdminPickClassMenu, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
    }
    return 0;
}

public Action Timer_OpenAdminPickClassMenu(Handle timer, DataPack dp)
{
    dp.Reset();
    int adminUid = dp.ReadCell();
    int targetUid = dp.ReadCell();

    int admin = GetClientOfUserId(adminUid);
    int target = GetClientOfUserId(targetUid);
    if (Mutiny_IsValidHuman(admin) && Mutiny_IsValidHuman(target))
    {
        ShowAdminPickClassMenu(admin, target);
    }
    return Plugin_Stop;
}

void ShowAdminPickClassMenu(int admin, int target)
{
    int targetUid = GetClientUserId(target);
    Menu menu = new Menu(MenuHandler_AdminPickClass);
    menu.SetTitle("%T", "Admin_PickClass_Title", admin, target);

    char info[24];
    FormatEx(info, sizeof(info), "%d:8", targetUid); Mutiny_AddMenuItemT(menu, info, admin, "%t", "Class_Tank");
    FormatEx(info, sizeof(info), "%d:3", targetUid); Mutiny_AddMenuItemT(menu, info, admin, "%t", "Class_Hunter");
    FormatEx(info, sizeof(info), "%d:6", targetUid); Mutiny_AddMenuItemT(menu, info, admin, "%t", "Class_Charger");
    FormatEx(info, sizeof(info), "%d:5", targetUid); Mutiny_AddMenuItemT(menu, info, admin, "%t", "Class_Jockey");
    FormatEx(info, sizeof(info), "%d:1", targetUid); Mutiny_AddMenuItemT(menu, info, admin, "%t", "Class_Smoker");
    FormatEx(info, sizeof(info), "%d:2", targetUid); Mutiny_AddMenuItemT(menu, info, admin, "%t", "Class_Boomer");
    FormatEx(info, sizeof(info), "%d:4", targetUid); Mutiny_AddMenuItemT(menu, info, admin, "%t", "Class_Spitter");
    FormatEx(info, sizeof(info), "%d:0", targetUid); Mutiny_AddMenuItemT(menu, info, admin, "%t", "Class_Random");
    menu.ExitButton = true;
    if (!menu.Display(admin, 30))
    {
        Mutiny_PrintToChatTag(admin, "%t", "Admin_MenuDisplayFailed");
    }
}

public int MenuHandler_AdminPickClass(Menu menu, MenuAction action, int admin, int item)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && Mutiny_IsValidHuman(admin))
    {
        RequestFrame(Frame_OpenAdminPickPlayerMenu, GetClientUserId(admin));
    }
    else if (action == MenuAction_Select && Mutiny_IsValidHuman(admin))
    {
        if (!CheckCommandAccess(admin, "sm_mutiny_force_turn", ADMFLAG_SLAY))
        {
            Mutiny_PrintToChatTag(admin, "%t", "Admin_NoAccess");
            return 0;
        }
        char info[24];
        menu.GetItem(item, info, sizeof(info));

        int targetUid = g_iAdminForceTargetUid[admin];
        int zc = 0;
        char parts[2][16];
        if (ExplodeString(info, ":", parts, 2, sizeof(parts[])) == 2)
        {
            targetUid = StringToInt(parts[0]);
            zc = StringToInt(parts[1]);
        }
        else
        {
            zc = StringToInt(info);
        }

        int target = GetClientOfUserId(targetUid);
        if (!Mutiny_IsValidHuman(target))
        {
            Mutiny_PrintToChatTag(admin, "%t", "Admin_TargetOffline");
            return 0;
        }
        if (zc == 0)
        {
            zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        }
        ExecuteAdminForceMutiny(admin, target, zc);
    }
    return 0;
}

void ExecuteAdminForceMutiny(int admin, int target, int zc)
{
    if (!g_bRoundActive || !L4D_HasMapStarted())
    {
        if (admin > 0) Mutiny_PrintToChatTag(admin, "%t", "Admin_RoundNotReady");
        else ReplyToCommand(admin, "[Left4Mutiny] %T", "Admin_RoundNotReady", LANG_SERVER);
        return;
    }

    char zName[32];
    Mutiny_GetZombieName(zc, zName, sizeof(zName));
    if (admin > 0)
    {
        LogMessage("[Left4Mutiny] Admin %L forcing %L to zombieClass=%d (%s) (team=%d, mutinied=%d, returning=%d)",
            admin, target, zc, zName, GetClientTeam(target), g_bIsMutinied[target] ? 1 : 0, g_bReturning[target] ? 1 : 0);
    }
    else
    {
        LogMessage("[Left4Mutiny] Console forcing %L to zombieClass=%d (%s) (team=%d, mutinied=%d, returning=%d)",
            target, zc, zName, GetClientTeam(target), g_bIsMutinied[target] ? 1 : 0, g_bReturning[target] ? 1 : 0);
    }

    // Guard against stale returning flag if player is already back on Survivor team
    if (g_bReturning[target] && GetClientTeam(target) == MUTINY_TEAM_SURVIVOR)
    {
        g_bReturning[target] = false;
        g_bIsMutinied[target] = false;
    }

    // If target is already mutinied on Team 3 and switching to another normal SI, switch cleanly!
    if (g_bIsMutinied[target] && !g_bReturning[target] && GetClientTeam(target) == MUTINY_TEAM_INFECTED)
    {
        if (zc != MUTINY_ZC_TANK)
        {
            if (IsPlayerAlive(target) && GetEntProp(target, Prop_Send, "m_isGhost") == 1)
            {
                g_iTargetClass[target] = zc;
                SafeSetInfectedClass(target, zc);
                SetEntProp(target, Prop_Send, "m_ghostSpawnState", 0);
            }
            else
            {
                delete g_hRespawnTimer[target];
                g_iTargetClass[target] = zc;
                if (IsPlayerAlive(target))
                {
                    g_bSuppressNextSIDeath[target] = true;
                    CleanupOwnedTankRocks(target);
                    ForcePlayerSuicide(target);
                    DataPack swDp = new DataPack();
                    swDp.WriteCell(GetClientUserId(target));
                    swDp.WriteCell(zc);
                    RequestFrame(Frame_AdminSwitchToGhost, swDp);
                }
                else
                {
                    EnterGhostStateSafely(target, zc);
                }
            }
            if (admin > 0)
            {
                Mutiny_PrintToChatAllTag("%t", "Admin_SwitchedClass", admin, target, zName);
            }
            else
            {
                Mutiny_PrintToChatAllTag("%t", "Console_SwitchedClass", target, zName);
            }
            return;
        }
        if (admin > 0)
        {
            Mutiny_PrintToChatTag(admin, "%t", "Admin_AlreadyMutiniedForTank", target);
        }
        return;
    }

    if (GetClientTeam(target) != MUTINY_TEAM_SURVIVOR)
    {
        if (admin > 0) Mutiny_PrintToChatTag(admin, "%t", "Admin_SurvivorOnly");
        else ReplyToCommand(admin, "[Left4Mutiny] %T", "Admin_SurvivorOnly", LANG_SERVER);
        return;
    }

    if (zc == MUTINY_ZC_TANK)
    {
        EnsureTeam3SlotHeadroom(1);
        float spawnPos[3];
        int refSurv = FindRandomAliveSurvivor();
        if (!FindGhostSpawnNearSurvivor(refSurv, MUTINY_ZC_TANK, spawnPos, false))
        {
            if (!FindGhostSpawnNearSurvivor(refSurv, MUTINY_ZC_TANK, spawnPos, true))
            {
                if (refSurv > 0)
                {
                    GetClientAbsOrigin(refSurv, spawnPos);
                    spawnPos[2] += 16.0;
                }
                else
                {
                    GetClientAbsOrigin(target, spawnPos);
                    spawnPos[2] += 16.0;
                }
            }
        }

        int tankBot = L4D2_SpawnTank(spawnPos, NULL_VECTOR);
        if (!Mutiny_IsValidClient(tankBot) || !IsPlayerAlive(tankBot))
        {
            // Retry directly near reference survivor if hidden spot failed to spawn Tank entity
            int fallbackSurv = (refSurv > 0) ? refSurv : target;
            GetClientAbsOrigin(fallbackSurv, spawnPos);
            spawnPos[2] += 16.0;
            tankBot = L4D2_SpawnTank(spawnPos, NULL_VECTOR);
        }
        if (!Mutiny_IsValidClient(tankBot) || !IsPlayerAlive(tankBot))
        {
            if (admin > 0) Mutiny_PrintToChatTag(admin, "%t", "Admin_TankSpawnFailed");
            else ReplyToCommand(admin, "[Left4Mutiny] %T", "Admin_TankSpawnFailed", LANG_SERVER);
            return;
        }

        StartMutinyBypassChecks(target, MutinyReason_TankTakeOver, MutinySpawn_TakeOverBot, MUTINY_ZC_TANK, 0.0, tankBot, 1);
        if (admin > 0)
        {
            Mutiny_PrintToChatAllTag("%t", "Admin_ForcedTank", admin, target);
        }
        else
        {
            Mutiny_PrintToChatAllTag("%t", "Console_ForcedTank", target);
        }
        return;
    }

    StartMutinyBypassChecks(target, MutinyReason_Custom, MutinySpawn_Ghost, zc, g_cvDefaultDuration.FloatValue, 0, g_cvMaxSpawns.IntValue);
    if (admin > 0)
    {
        Mutiny_PrintToChatAllTag("%t", "Admin_ForcedSI", admin, target, zName);
    }
    else
    {
        Mutiny_PrintToChatAllTag("%t", "Console_ForcedSI", target, zName);
    }
}

public Action Cmd_AdminForceTurn(int client, int args)
{
    if (client > 0)
    {
        if ((GetGameTime() - g_fLastAdminCmdTime[client]) < 0.1)
        {
            return Plugin_Handled;
        }
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_force_turn", ADMFLAG_SLAY))
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            return Plugin_Handled;
        }
    }
    if (args < 1)
    {
        if (Mutiny_IsValidHuman(client))
        {
            ShowAdminPickPlayerMenu(client);
        }
        else
        {
            ReplyToCommand(client, "[Left4Mutiny] %T", "Admin_Usage_ForceTurn", LANG_SERVER);
        }
        return Plugin_Handled;
    }

    char argTarget[64], argClass[32];
    GetCmdArg(1, argTarget, sizeof(argTarget));
    argClass[0] = '\0';
    if (args >= 2)
    {
        GetCmdArg(2, argClass, sizeof(argClass));
    }
    ExecuteAdminForceTurnArgs(client, argTarget, argClass);
    return Plugin_Handled;
}

void ExecuteAdminForceTurnArgs(int client, const char[] argTarget, const char[] argClass)
{
    int target = FindTarget(client, argTarget, true, false);
    if (target <= 0 || !Mutiny_IsValidHuman(target))
    {
        return;
    }

    int zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
    if (argClass[0] != '\0')
    {
        if (StrContains(argClass, "tan", false) == 0) zc = MUTINY_ZC_TANK;
        else if (StrContains(argClass, "hun", false) == 0) zc = MUTINY_ZC_HUNTER;
        else if (StrContains(argClass, "cha", false) == 0) zc = MUTINY_ZC_CHARGER;
        else if (StrContains(argClass, "joc", false) == 0) zc = MUTINY_ZC_JOCKEY;
        else if (StrContains(argClass, "smo", false) == 0) zc = MUTINY_ZC_SMOKER;
        else if (StrContains(argClass, "boo", false) == 0) zc = MUTINY_ZC_BOOMER;
        else if (StrContains(argClass, "spi", false) == 0) zc = MUTINY_ZC_SPITTER;
    }

    ExecuteAdminForceMutiny(client, target, zc);
}

public void Frame_AdminSwitchToGhost(DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    int zc = dp.ReadCell();
    delete dp;

    int target = GetClientOfUserId(userid);
    if (target > 0 && target <= MaxClients)
    {
        g_bSuppressNextSIDeath[target] = false;
    }
    if (!g_bRoundActive || !Mutiny_IsValidHuman(target) || !g_bIsMutinied[target] || g_bReturning[target])
    {
        return;
    }
    if (GetClientTeam(target) == MUTINY_TEAM_INFECTED)
    {
        EnterGhostStateSafely(target, zc);
    }
}

public Action Cmd_ReturnNow(int client, int args)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Handled;
    }
    if (!g_bIsMutinied[client])
    {
        if (IsCoreModeActive() && (GetClientTeam(client) == MUTINY_TEAM_INFECTED || g_bPendingTransitionRecover[client]))
        {
            RecoverStrandedClientToSurvivor(client, true);
            return Plugin_Handled;
        }
        Mutiny_PrintToChatTag(client, "%t", "Core_NotMutinied");
        return Plugin_Handled;
    }
    ReturnClientToSurvivor(client, MutinyReturn_Manual);
    return Plugin_Handled;
}

public Action Cmd_AdminForceBack(int client, int args)
{
    if (client > 0)
    {
        if ((GetGameTime() - g_fLastAdminCmdTime[client]) < 0.1)
        {
            return Plugin_Handled;
        }
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            return Plugin_Handled;
        }
    }
    char arg[64];
    arg[0] = '\0';
    if (args >= 1)
    {
        GetCmdArg(1, arg, sizeof(arg));
    }
    ExecuteAdminForceBackArgs(client, arg);
    return Plugin_Handled;
}

void ExecuteAdminForceBackArgs(int client, const char[] arg)
{
    if (arg[0] == '\0')
    {
        RecallAllMutinied(MutinyReturn_AdminForce, false);
        if (client > 0)
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_ForceBackAllDone");
        }
        else
        {
            ReplyToCommand(client, "[Left4Mutiny] %T", "Admin_ForceBackAllDone", LANG_SERVER);
        }
        return;
    }

    int target = FindTarget(client, arg, true, false);
    if (target <= 0)
    {
        return;
    }
    if (!g_bIsMutinied[target])
    {
        if (client > 0)
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_TargetNotMutinied", target);
        }
        else
        {
            ReplyToCommand(client, "[Left4Mutiny] %T", "Admin_TargetNotMutiniedPlain", LANG_SERVER, target);
        }
        return;
    }
    ReturnClientToSurvivor(target, MutinyReturn_AdminForce);
    if (client > 0)
    {
        Mutiny_PrintToChatTag(client, "%t", "Admin_ForceBackOneDone", target);
    }
    else
    {
        ReplyToCommand(client, "[Left4Mutiny] %T", "Admin_ForceBackOneDonePlain", LANG_SERVER, target);
    }
}

public void OnModeEnableCvarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (!IsCoreModeActive())
    {
        RecallAllMutinied(MutinyReturn_AdminForce, false);
        CreateTimer(0.6, Timer_DelayedRestoreProtection, _, TIMER_FLAG_NO_MAPCHANGE);
    }
}

public void OnEnableCvarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    bool enabled = convar.BoolValue;
    if (!enabled)
    {
        RecallAllMutinied(MutinyReturn_AdminForce, false);
        CreateTimer(0.6, Timer_DelayedRestoreProtection, _, TIMER_FLAG_NO_MAPCHANGE);
        Mutiny_PrintToChatAllTag("%t", "Admin_PluginDisabledAll");
    }
    else
    {
        Mutiny_PrintToChatAllTag("%t", "Admin_PluginEnabledAll");
    }

    Call_StartForward(g_fwdOnEnableChanged);
    Call_PushCell(enabled);
    Call_Finish();
}

public Action Timer_DelayedRestoreProtection(Handle timer)
{
    if (!IsCoreModeActive())
    {
        RestoreServerProtection();
    }
    return Plugin_Stop;
}

public Action Cmd_AdminToggle(int client, int args)
{
    if (client > 0)
    {
        if ((GetGameTime() - g_fLastAdminCmdTime[client]) < 0.1)
        {
            return Plugin_Handled;
        }
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG))
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            return Plugin_Handled;
        }
    }
    bool targetState = !g_cvEnable.BoolValue;
    if (args >= 1)
    {
        char arg[16];
        GetCmdArg(1, arg, sizeof(arg));
        targetState = (StringToInt(arg) != 0);
    }
    g_cvEnable.BoolValue = targetState;
    if (client > 0)
    {
        Mutiny_PrintToChatTag(client, "%t", targetState ? "Admin_ToggledOn" : "Admin_ToggledOff");
    }
    else
    {
        ReplyToCommand(client, "[Left4Mutiny] %T", targetState ? "Admin_ToggledOn" : "Admin_ToggledOff", LANG_SERVER);
    }
    return Plugin_Handled;
}

public Action Cmd_AdminReloadAll(int client, int args)
{
    if (client > 0)
    {
        if ((GetGameTime() - g_fLastAdminCmdTime[client]) < 0.1)
        {
            return Plugin_Handled;
        }
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_reload", ADMFLAG_CONFIG))
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            return Plugin_Handled;
        }
    }
    ExecuteAdminReloadAll(client);
    return Plugin_Handled;
}

// Pre-chat listener for admin commands: runs BEFORE other chat plugins / triggers,
// reliably handling !, / and full-width ！ in say & say_team.
public Action Listener_AdminChatSay(int client, const char[] command, int argc)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Continue;
    }

    char text[192];
    GetCmdArgString(text, sizeof(text));
    TrimString(text);
    StripQuotes(text);
    TrimString(text);

    int offset = 0;
    bool isSilent = false;
    if (text[0] == '!')
    {
        offset = 1;
    }
    else if (text[0] == '/')
    {
        offset = 1;
        isSilent = true;
    }
    else if (StrContains(text, "！") == 0)
    {
        offset = 3; // UTF-8 full-width '！' (0xEF 0xBC 0x81)
    }
    else
    {
        return Plugin_Continue;
    }

    char tokens[3][64];
    int count = ExplodeString(text[offset], " ", tokens, 3, sizeof(tokens[]));
    if (count < 1 || tokens[0][0] == '\0')
    {
        return Plugin_Continue;
    }

    if (StrEqual(tokens[0], "mforceturn", false) || StrEqual(tokens[0], "mutiny_force_turn", false))
    {
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_force_turn", ADMFLAG_SLAY))
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            return isSilent ? Plugin_Handled : Plugin_Continue;
        }
        if (count < 2 || tokens[1][0] == '\0')
        {
            ShowAdminPickPlayerMenu(client);
        }
        else
        {
            ExecuteAdminForceTurnArgs(client, tokens[1], (count >= 3) ? tokens[2] : "");
        }
        return isSilent ? Plugin_Handled : Plugin_Continue;
    }
    else if (StrEqual(tokens[0], "mforceback", false) || StrEqual(tokens[0], "mutiny_force_back", false))
    {
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            return isSilent ? Plugin_Handled : Plugin_Continue;
        }
        ExecuteAdminForceBackArgs(client, (count >= 2) ? tokens[1] : "");
        return isSilent ? Plugin_Handled : Plugin_Continue;
    }
    else if (StrEqual(tokens[0], "mtoggle", false) || StrEqual(tokens[0], "mutiny_toggle", false))
    {
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG))
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            return isSilent ? Plugin_Handled : Plugin_Continue;
        }
        bool targetState = !g_cvEnable.BoolValue;
        if (count >= 2 && tokens[1][0] != '\0')
        {
            targetState = (StringToInt(tokens[1]) != 0);
        }
        g_cvEnable.BoolValue = targetState;
        Mutiny_PrintToChatTag(client, "%t", targetState ? "Admin_ToggledOn" : "Admin_ToggledOff");
        return isSilent ? Plugin_Handled : Plugin_Continue;
    }
    else if (StrEqual(tokens[0], "mreload", false) || StrEqual(tokens[0], "mutiny_reload", false))
    {
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_reload", ADMFLAG_CONFIG))
        {
            Mutiny_PrintToChatTag(client, "%t", "Admin_NoAccess");
            return isSilent ? Plugin_Handled : Plugin_Continue;
        }
        ExecuteAdminReloadAll(client);
        return isSilent ? Plugin_Handled : Plugin_Continue;
    }

    return Plugin_Continue;
}

void ExecuteAdminReloadAll(int client)
{
    if (client > 0)
    {
        Mutiny_PrintToChatTag(client, "%t", "Admin_Reloading");
    }
    else
    {
        ReplyToCommand(client, "[Left4Mutiny] %T", "Admin_Reloading", LANG_SERVER);
    }
    RecallAllMutinied(MutinyReturn_AdminForce, false);
    CreateTimer(0.4, Timer_ExecuteReloadAll, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_ExecuteReloadAll(Handle timer)
{
    RestoreServerProtection();
    ServerCommand("sm plugins reload l4d2_mutiny_core");
    ServerCommand("sm plugins reload l4d2_mutiny_voluntary");
    ServerCommand("sm plugins reload l4d2_mutiny_tank");
    ServerCommand("sm plugins reload l4d2_mutiny_revenge");
    ServerCommand("sm plugins reload l4d2_mutiny_ffking");
    ServerCommand("sm plugins reload l4d2_mutiny_announcer");
    ServerCommand("sm plugins reload l4d2_mutiny_blame");
    return Plugin_Stop;
}

