// Left4Mutiny Core Submodule: Player Vote Toggle (!mvotemutiny) & SourceMod !admin (adminmenu) Integration

// ============================================================================
// Player Chapter-Scoped Vote Toggle (!mvotemutiny)
// ============================================================================
public Action Timer_StartVoteMutinyToggle(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(client))
    {
        Cmd_VoteMutinyToggle(client, 0);
    }
    return Plugin_Stop;
}

public Action Cmd_VoteMutinyToggle(int client, int args)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Handled;
    }
    if (!g_cvVoteEnable.BoolValue)
    {
        Mutiny_PrintToChatTag(client, "%t", "Vote_Disabled");
        return Plugin_Handled;
    }
    if (!g_cvEnable.BoolValue)
    {
        Mutiny_PrintToChatTag(client, "%t", "Deny_Disabled");
        return Plugin_Handled;
    }
    if (!L4D_HasMapStarted() || !L4D2_IsGenericCooperativeMode() || L4D_IsVersusMode())
    {
        Mutiny_PrintToChatTag(client, "%t", "Deny_ModeOnly");
        return Plugin_Handled;
    }
    if (IsVoteInProgress())
    {
        Mutiny_PrintToChatTag(client, "%t", "Vote_InProgress");
        return Plugin_Handled;
    }

    float now = GetGameTime();
    if (now < g_fNextVoteTime)
    {
        Mutiny_PrintToChatTag(client, "%t", "Vote_Cooldown", RoundToCeil(g_fNextVoteTime - now));
        return Plugin_Handled;
    }

    // Target state: if currently paused by vote -> vote to resume; otherwise vote to pause for this chapter
    bool targetPause = !g_bChapterVotePaused;
    g_bPendingVotePauseTarget = targetPause;
    g_fNextVoteTime = now + g_cvVoteCooldown.FloatValue;

    Menu voteMenu = new Menu(MenuHandler_VoteMutinyToggle, MENU_ACTIONS_ALL);
    voteMenu.SetTitle("%T", targetPause ? "Vote_Menu_TitlePause" : "Vote_Menu_TitleResume", client);
    voteMenu.AddItem("yes", "Yes");
    voteMenu.AddItem("no",  "No");
    voteMenu.ExitButton = false;

    Mutiny_PrintToChatAllTag("%t", targetPause ? "Vote_StartedPause" : "Vote_StartedResume", client);
    voteMenu.DisplayVoteToAll(20);
    return Plugin_Handled;
}

public int MenuHandler_VoteMutinyToggle(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    else if (action == MenuAction_Display)
    {
        char title[128];
        FormatEx(title, sizeof(title), "%T", g_bPendingVotePauseTarget ? "Vote_Menu_TitlePause" : "Vote_Menu_TitleResume", param1);
        Panel panel = view_as<Panel>(param2);
        panel.SetTitle(title);
    }
    else if (action == MenuAction_DisplayItem)
    {
        char info[16], display[64];
        menu.GetItem(param2, info, sizeof(info));
        if (StrEqual(info, "yes"))
        {
            FormatEx(display, sizeof(display), "%T", "Vote_Choice_Yes", param1);
            return RedrawMenuItem(display);
        }
        if (StrEqual(info, "no"))
        {
            FormatEx(display, sizeof(display), "%T", "Vote_Choice_No", param1);
            return RedrawMenuItem(display);
        }
    }
    else if (action == MenuAction_VoteCancel)
    {
        Mutiny_PrintToChatAllTag("%t", "Vote_Failed");
    }
    else if (action == MenuAction_VoteEnd)
    {
        char winInfo[16];
        int winningVotes = 0;
        int totalVotes = 0;
        menu.GetItem(param1, winInfo, sizeof(winInfo));
        GetMenuVoteInfo(param2, winningVotes, totalVotes);

        float ratio = (totalVotes > 0) ? (float(winningVotes) / float(totalVotes)) : 0.0;
        if (StrEqual(winInfo, "yes") && ratio >= g_cvVoteRatio.FloatValue)
        {
            g_bChapterVotePaused = g_bPendingVotePauseTarget;
            if (g_bChapterVotePaused)
            {
                RecallAllMutinied(MutinyReturn_AdminForce, false);
                CreateTimer(0.6, Timer_DelayedRestoreProtection, _, TIMER_FLAG_NO_MAPCHANGE);
                Mutiny_PrintToChatAllTag("%t", "Vote_PassedPause", RoundToNearest(ratio * 100.0));
                Call_StartForward(g_fwdOnEnableChanged);
                Call_PushCell(false);
                Call_Finish();
            }
            else
            {
                Mutiny_PrintToChatAllTag("%t", "Vote_PassedResume", RoundToNearest(ratio * 100.0));
                Call_StartForward(g_fwdOnEnableChanged);
                Call_PushCell(true);
                Call_Finish();
            }
        }
        else
        {
            Mutiny_PrintToChatAllTag("%t", "Vote_Failed");
        }
    }
    return 0;
}

// ============================================================================
// SourceMod Native Admin Menu (!admin) Integration (Optional adminmenu.smx)
// ============================================================================
#if defined _adminmenu_included
public void OnAdminMenuReady(Handle aTopMenu)
{
    TopMenu topmenu = TopMenu.FromHandle(aTopMenu);
    if (topmenu == null || topmenu == g_hTopMenu)
    {
        return;
    }

    g_hTopMenu = topmenu;

    TopMenuObject cat = g_hTopMenu.FindCategory("left4mutiny_admin");
    if (cat == INVALID_TOPMENUOBJECT)
    {
        cat = g_hTopMenu.AddCategory("left4mutiny_admin", AdminMenu_CategoryHandler, "sm_mutiny_force_turn", ADMFLAG_SLAY);
    }
    if (cat == INVALID_TOPMENUOBJECT)
    {
        return;
    }

    g_hTopMenu.AddItem("l4m_admin_forceturn", AdminMenu_ItemHandler, cat, "sm_mutiny_force_turn", ADMFLAG_SLAY);
    g_hTopMenu.AddItem("l4m_admin_recallone", AdminMenu_ItemHandler, cat, "sm_mutiny_force_back", ADMFLAG_SLAY);
    g_hTopMenu.AddItem("l4m_admin_recallall", AdminMenu_ItemHandler, cat, "sm_mutiny_force_back", ADMFLAG_SLAY);
    g_hTopMenu.AddItem("l4m_admin_toggle",    AdminMenu_ItemHandler, cat, "sm_mutiny_toggle",     ADMFLAG_CONFIG);
    g_hTopMenu.AddItem("l4m_admin_reload",    AdminMenu_ItemHandler, cat, "sm_mutiny_reload",     ADMFLAG_CONFIG);
}

public void AdminMenu_CategoryHandler(TopMenu topmenu, TopMenuAction action, TopMenuObject object_id, int param, char[] buffer, int maxlength)
{
    if (action == TopMenuAction_DisplayTitle)
    {
        FormatEx(buffer, maxlength, "%T", "AdminMenu_CategoryTitle", param);
    }
    else if (action == TopMenuAction_DisplayOption)
    {
        FormatEx(buffer, maxlength, "%T", "AdminMenu_CategoryName", param);
    }
}

public void AdminMenu_ItemHandler(TopMenu topmenu, TopMenuAction action, TopMenuObject object_id, int param, char[] buffer, int maxlength)
{
    char objName[32];
    topmenu.GetObjName(object_id, objName, sizeof(objName));

    if (action == TopMenuAction_DisplayOption)
    {
        if (StrEqual(objName, "l4m_admin_forceturn"))
        {
            FormatEx(buffer, maxlength, "%T", "MainMenu_AdminForceTurn", param);
        }
        else if (StrEqual(objName, "l4m_admin_recallone"))
        {
            FormatEx(buffer, maxlength, "%T", "MainMenu_AdminRecallOne", param);
        }
        else if (StrEqual(objName, "l4m_admin_recallall"))
        {
            FormatEx(buffer, maxlength, "%T", "MainMenu_AdminRecallAll", param);
        }
        else if (StrEqual(objName, "l4m_admin_toggle"))
        {
            char enSt[24];
            FormatEx(enSt, sizeof(enSt), "%T", g_cvEnable.BoolValue ? "State_Enabled" : "State_Disabled", param);
            FormatEx(buffer, maxlength, "%T", "MainMenu_AdminToggle", param, enSt);
        }
        else if (StrEqual(objName, "l4m_admin_reload"))
        {
            FormatEx(buffer, maxlength, "%T", "MainMenu_AdminReload", param);
        }
    }
    else if (action == TopMenuAction_SelectOption && Mutiny_IsValidHuman(param))
    {
        if (StrEqual(objName, "l4m_admin_forceturn"))
        {
            CreateTimer(0.1, Timer_OpenAdminPickPlayerMenu, GetClientUserId(param), TIMER_FLAG_NO_MAPCHANGE);
        }
        else if (StrEqual(objName, "l4m_admin_recallone"))
        {
            CreateTimer(0.1, Timer_OpenAdminRecallOneMenu, GetClientUserId(param), TIMER_FLAG_NO_MAPCHANGE);
        }
        else if (StrEqual(objName, "l4m_admin_recallall"))
        {
            int count = GetActiveMutinyCount();
            if (count <= 0)
            {
                Mutiny_PrintToChatTag(param, "%t", "Admin_NoMutiniedPlayers");
            }
            else
            {
                RecallAllMutinied(MutinyReturn_AdminForce, false);
                Mutiny_PrintToChatAllTag("%t", "Admin_RecalledAll", param);
            }
            topmenu.Display(param, TopMenuPosition_LastCategory);
        }
        else if (StrEqual(objName, "l4m_admin_toggle"))
        {
            g_cvEnable.BoolValue = !g_cvEnable.BoolValue;
            topmenu.Display(param, TopMenuPosition_LastCategory);
        }
        else if (StrEqual(objName, "l4m_admin_reload"))
        {
            ExecuteAdminReloadAll(param);
        }
    }
}
#endif
