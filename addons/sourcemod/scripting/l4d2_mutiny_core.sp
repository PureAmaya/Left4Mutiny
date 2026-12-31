#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <clientprefs>
#include <left4dhooks>
#undef REQUIRE_PLUGIN
#tryinclude <adminmenu>
#define REQUIRE_PLUGIN
#define L4D2_MUTINY_CORE_BUILD
#include <l4d2_mutiny>

public Plugin myinfo =
{
    name        = "Left4Mutiny - Core",
    author      = "早八时睡觉的你",
    description = "纯战役临时反水核心：状态机、Bot托管/还原、动态名额、娱乐平衡、防判负、安全屋回收与Charger防出界保护",
    version     = L4D2_MUTINY_VERSION,
    url         = "https://github.com/PureAmaya/Left4Mutiny"
};

// ============================================================================
// ConVars
// ============================================================================
ConVar g_cvEnable;
ConVar g_cvEnableCoop;
ConVar g_cvEnableRealism;
ConVar g_cvPlayerDivisor;
ConVar g_cvAllowLowPopTest;
ConVar g_cvTankMinPlayers;
ConVar g_cvTankMaxActive;
ConVar g_cvTankBypassSlotLimit;
ConVar g_cvMaxSpawns;
ConVar g_cvDefaultDuration;
ConVar g_cvRespawnDelay;
ConVar g_cvRespawnRandomClass;
ConVar g_cvGhostTimeout;
ConVar g_cvGhostTimeoutAction;
ConVar g_cvBlockAutoDeploy;
ConVar g_cvGhostLosCheck;
ConVar g_cvGhostMinDist;
ConVar g_cvLadderGuide;
ConVar g_cvInfectedVersusHud;
ConVar g_cvSurvivorGlow;
ConVar g_cvFarWarpDist;
ConVar g_cvFarWarpAutoDelay;
ConVar g_cvFarWarpCooldown;
ConVar g_cvGlobalCooldown;
ConVar g_cvInfiniteDeadBeforeRescue;
ConVar g_cvSIHpMult;
ConVar g_cvSIDmgMult;
ConVar g_cvTankHpMult;
ConVar g_cvTankDmgMult;
ConVar g_cvSafeRoomBlockPct;
ConVar g_cvChargerOOBProtect;
ConVar g_cvChargerOOBAll;
ConVar g_cvBotSmartEnable;
ConVar g_cvBotSmartHeal;
ConVar g_cvBotHealTeammateRange;
ConVar g_cvBotPillsRedHp;
ConVar g_cvBotMedkitRealHp;
ConVar g_cvJoinHint;
ConVar g_cvVoteEnable;
ConVar g_cvVoteRatio;
ConVar g_cvVoteCooldown;
ConVar g_cvUpdateCheck;

// Chapter-scoped player vote state & SourceMod Admin Menu handle
bool    g_bChapterVotePaused = false;
bool    g_bPendingVotePauseTarget = false;
float   g_fNextVoteTime = 0.0;
#if defined _adminmenu_included
TopMenu g_hTopMenu = null;
#endif

// Engine ConVars we temporarily manage with ref-counting
ConVar g_cvSbAllBotGame;
ConVar g_cvAllowAllBotTeam;
ConVar g_cvDirectorNoHumanZombies;
ConVar g_cvZMaxPlayerZombies;
ConVar g_cvMpGameMode;
ConVar g_cvSvDisableGlowSurvivors;

#define MAX_CACHED_LADDERS 512
#define LADDER_BEAM_SPRITE "materials/sprites/laserbeam.vmt"
int   g_iBeamSprite = -1;
int   g_iCachedLadderCount = 0;
int   g_iLadderEntRef[MAX_CACHED_LADDERS];
int   g_iLadderTeam[MAX_CACHED_LADDERS];
float g_vLadderCenter[MAX_CACHED_LADDERS][3];
float g_vLadderLeftBot[MAX_CACHED_LADDERS][3];
float g_vLadderLeftTop[MAX_CACHED_LADDERS][3];
float g_vLadderRightBot[MAX_CACHED_LADDERS][3];
float g_vLadderRightTop[MAX_CACHED_LADDERS][3];
float g_fNextLadderDrawTime = 0.0;

bool g_bProtectionActive = false;
int  g_iOrigSbAllBotGame = 0;
int  g_iOrigAllowAllBotTeam = 0;
int  g_iOrigDirectorNoHumanZombies = 1;
bool g_bZMaxZombiesBumped = false;
int  g_iOrigZMaxPlayerZombies = 4;

// ClientPrefs & Session Preference Cache
Handle    g_hOptInCookie = null;
Handle    g_hOptInTankCookie = null;
StringMap g_hOptInMemCache = null;

// Global Forwards
GlobalForward g_fwdOnEnableChanged;
GlobalForward g_fwdOnStartPre;
GlobalForward g_fwdOnStartPost;
GlobalForward g_fwdOnPreAnnounce;
GlobalForward g_fwdOnEnd;
GlobalForward g_fwdOnChargerOOBSaved;
GlobalForward g_fwdOnDeadRescued;

// ============================================================================
// Per-Client State (Sized to MAXPLAYERS + 1 for Multiplayer Plugin Support)
// ============================================================================
bool            g_bIsMutinied[MAXPLAYERS + 1];
bool            g_bReturning[MAXPLAYERS + 1];
bool            g_bExpectingBotReplace[MAXPLAYERS + 1];
bool            g_bWasDeadUnrescued[MAXPLAYERS + 1];
bool            g_bHpScaledThisLife[MAXPLAYERS + 1];
bool            g_bAllowPluginMaterialize[MAXPLAYERS + 1];
bool            g_bSpoofedVersusMode[MAXPLAYERS + 1];
bool            g_bSuppressNextSIDeath[MAXPLAYERS + 1];
bool            g_bOptIn[MAXPLAYERS + 1];
bool            g_bOptInTank[MAXPLAYERS + 1];
bool            g_bOptInLoaded[MAXPLAYERS + 1];
bool            g_bJoinNotified[MAXPLAYERS + 1];
bool            g_bPendingTransitionRecover[MAXPLAYERS + 1];
float           g_fStrandedTeam3Since[MAXPLAYERS + 1];
float           g_fNextStrandedRecover[MAXPLAYERS + 1];
float           g_fLastAdminCmdTime[MAXPLAYERS + 1];
int             g_iAdminForceTargetUid[MAXPLAYERS + 1];
MutinyReason    g_eReason[MAXPLAYERS + 1];
MutinySpawnMode g_eSpawnMode[MAXPLAYERS + 1];
int             g_iTargetClass[MAXPLAYERS + 1];
int             g_iTargetBotUserId[MAXPLAYERS + 1];
int             g_iOwnedBotUserId[MAXPLAYERS + 1];
int             g_iKillerUserId[MAXPLAYERS + 1];
int             g_iDeathCount[MAXPLAYERS + 1];
int             g_iMaxSpawns[MAXPLAYERS + 1];
int             g_iTankOrigMaxHp[MAXPLAYERS + 1];
int             g_iRespawnCountdown[MAXPLAYERS + 1];
float           g_fCooldownEnd[MAXPLAYERS + 1];
float           g_fMutinyEndTime[MAXPLAYERS + 1];
float           g_fNextGhostWarp[MAXPLAYERS + 1];
float           g_fNextGhostClassSwitch[MAXPLAYERS + 1];
float           g_fNextGhostAttack[MAXPLAYERS + 1];
float           g_fGhostEnterTime[MAXPLAYERS + 1];
float           g_fFarFromSurvSince[MAXPLAYERS + 1];
float           g_fNextFarWarpTime[MAXPLAYERS + 1];
float           g_fNextFarWarpHint[MAXPLAYERS + 1];
int             g_iSurvGlowEntRef[MAXPLAYERS + 1];
int             g_iSurvGlowColor[MAXPLAYERS + 1];
char            g_sSurvGlowModel[MAXPLAYERS + 1][128];
int             g_iLastButtons[MAXPLAYERS + 1];
Handle          g_hDurationTimer[MAXPLAYERS + 1];
Handle          g_hGhostTimer[MAXPLAYERS + 1];
Handle          g_hRespawnTimer[MAXPLAYERS + 1];

// Fallback survivor snapshot (used only if hosted Bot entity vanishes abnormally,
// plus post-return weapon safety guard against fresh-spawn weapon wipes)
bool            g_bHasSnapshot[MAXPLAYERS + 1];
int             g_iSnapHealth[MAXPLAYERS + 1];
float           g_fSnapTempHealth[MAXPLAYERS + 1];
int             g_iSnapRevives[MAXPLAYERS + 1];
int             g_iSnapThirdStrike[MAXPLAYERS + 1];
int             g_iSnapCharacter[MAXPLAYERS + 1];
char            g_sSnapModel[MAXPLAYERS + 1][128];
float           g_vSnapOrigin[MAXPLAYERS + 1][3];
char            g_sSnapWeapons[MAXPLAYERS + 1][5][64];
bool            g_bSnapDualPistol[MAXPLAYERS + 1];
int             g_iSnapPrimaryClip[MAXPLAYERS + 1];
int             g_iSnapPrimaryAmmo[MAXPLAYERS + 1];
int             g_iSnapPrimaryUpgrades[MAXPLAYERS + 1];
int             g_iSnapPrimaryUpgradedAmmo[MAXPLAYERS + 1];

// Post-return weapon backup (persists across the 0.25s post-return verification timer)
bool            g_bHasPostWeaponBackup[MAXPLAYERS + 1];
char            g_sPostWeapons[MAXPLAYERS + 1][5][64];
bool            g_bPostDualPistol[MAXPLAYERS + 1];
int             g_iPostPrimaryClip[MAXPLAYERS + 1];
int             g_iPostPrimaryAmmo[MAXPLAYERS + 1];
int             g_iPostPrimaryUpgrades[MAXPLAYERS + 1];
int             g_iPostPrimaryUpgradedAmmo[MAXPLAYERS + 1];

// Charger OOB safe-spot cache
float           g_vLastSafePos[MAXPLAYERS + 1][3];
bool            g_bHasSafePos[MAXPLAYERS + 1];
float           g_vChargerSafePos[MAXPLAYERS + 1][3];
float           g_fLastChargedTime[MAXPLAYERS + 1];
int             g_iLastChargerUserId[MAXPLAYERS + 1];
bool            g_bPendingOOBSave[MAXPLAYERS + 1];

// Hosted Bot smart AI cooldowns
float           g_fBotNextHealCheck[MAXPLAYERS + 1];
int             g_iBotForceAttackFrames[MAXPLAYERS + 1];

bool            g_bRoundActive = false;
bool            g_bSafeRoomRecalled = false;
bool            g_bTeamLeftSafeAreaFallback = false;
bool            g_bHasRoundStartOrigin = false;
float           g_vRoundStartOrigin[3];
Handle          g_hThinkTimer = null;

// Optional left4dhooks nav/unstuck/visibility native availability (supports older & v1.166-1.168+ left4dhooks)
bool            g_bHasNativeNearestNav = false;
bool            g_bHasNativeBuildPath = false;
bool            g_bHasNativeWarpStuck = false;
bool            g_bHasNativeNavBlocked = false;
bool            g_bHasNativeNavPotVis = false;
bool            g_bHasNativeNavCompVis = false;

// ============================================================================
// Plugin Lifecycle & Natives Registration
// ============================================================================
public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    CreateNative("Mutiny_IsEnabled",             Native_IsEnabled);
    CreateNative("Mutiny_CanTurn",               Native_CanTurn);
    CreateNative("Mutiny_RequestTurn",           Native_RequestTurn);
    CreateNative("Mutiny_ForceReturn",           Native_ForceReturn);
    CreateNative("Mutiny_NotifyPreMutiny",       Native_NotifyPreMutiny);
    CreateNative("Mutiny_IsMutinied",            Native_IsMutinied);
    CreateNative("Mutiny_GetActiveCount",        Native_GetActiveCount);
    CreateNative("Mutiny_GetMaxActiveSlots",     Native_GetMaxActiveSlots);
    CreateNative("Mutiny_GetEffectiveHumanCount",Native_GetEffectiveHumanCount);
    CreateNative("Mutiny_GetRemainingCooldown",  Native_GetRemainingCooldown);
    CreateNative("Mutiny_GetClientOptIn",        Native_GetClientOptIn);
    CreateNative("Mutiny_SetClientOptIn",        Native_SetClientOptIn);
    CreateNative("Mutiny_GetClientTankOptIn",    Native_GetClientTankOptIn);
    CreateNative("Mutiny_SetClientTankOptIn",    Native_SetClientTankOptIn);
    CreateNative("Mutiny_IsTargetBotReserved",   Native_IsTargetBotReserved);
    CreateNative("Mutiny_GetOwnedSurvivorBot",   Native_GetOwnedSurvivorBot);
    CreateNative("Mutiny_GetReason",             Native_GetReason);
    CreateNative("Mutiny_GetDeathCount",         Native_GetDeathCount);
    CreateNative("Mutiny_GetMaxSpawns",          Native_GetMaxSpawns);
    CreateNative("Mutiny_IsDeadUnrescued",       Native_IsDeadUnrescued);
    CreateNative("Mutiny_SetKillerUserId",       Native_SetKillerUserId);
    CreateNative("Mutiny_GetKillerUserId",       Native_GetKillerUserId);
    CreateNative("Mutiny_IsInSafeRoomBlockZone", Native_IsInSafeRoomBlockZone);

    MarkNativeAsOptional("L4D_GetNearestNavArea");
    MarkNativeAsOptional("L4D2_NavAreaBuildPath");
    MarkNativeAsOptional("L4D_WarpToValidPositionIfStuck");
    MarkNativeAsOptional("L4D_NavArea_IsBlocked");
    MarkNativeAsOptional("L4D_IsPotentiallyVisibleToTeam");
    MarkNativeAsOptional("L4D_IsCompletelyVisibleToTeam");
    MarkUpdateCheckNativesOptional();

    RegPluginLibrary("l4d2_mutiny_core");
    return APLRes_Success;
}

public void OnAllPluginsLoaded()
{
    g_bHasNativeNearestNav = (GetFeatureStatus(FeatureType_Native, "L4D_GetNearestNavArea") == FeatureStatus_Available);
    g_bHasNativeBuildPath  = (GetFeatureStatus(FeatureType_Native, "L4D2_NavAreaBuildPath") == FeatureStatus_Available);
    g_bHasNativeWarpStuck  = (GetFeatureStatus(FeatureType_Native, "L4D_WarpToValidPositionIfStuck") == FeatureStatus_Available);
    g_bHasNativeNavBlocked = (GetFeatureStatus(FeatureType_Native, "L4D_NavArea_IsBlocked") == FeatureStatus_Available);
    g_bHasNativeNavPotVis  = (GetFeatureStatus(FeatureType_Native, "L4D_IsPotentiallyVisibleToTeam") == FeatureStatus_Available);
    g_bHasNativeNavCompVis = (GetFeatureStatus(FeatureType_Native, "L4D_IsCompletelyVisibleToTeam") == FeatureStatus_Available);
    DetectUpdateCheckSupport();

#if defined _adminmenu_included
    TopMenu topmenu;
    if (LibraryExists("adminmenu") && (topmenu = GetAdminTopMenu()) != null)
    {
        OnAdminMenuReady(topmenu);
    }
#endif
}

public void OnLibraryRemoved(const char[] name)
{
#if defined _adminmenu_included
    if (StrEqual(name, "adminmenu"))
    {
        g_hTopMenu = null;
    }
#endif
}

public void OnPluginStart()
{
    LoadTranslations("common.phrases");
    LoadTranslations("l4d2_mutiny.phrases");

    g_cvEnable                   = CreateConVar("l4d2_mutiny_enable", "1", "是否启用 Left4Mutiny 反水娱乐核心 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvEnableCoop               = CreateConVar("l4d2_mutiny_enable_coop", "1", "是否在普通战役模式(coop)下启用反水娱乐 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvEnableRealism            = CreateConVar("l4d2_mutiny_enable_realism", "1", "是否在写实模式(realism)下启用反水娱乐 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvPlayerDivisor            = CreateConVar("l4d2_mutiny_player_divisor", "3", "同时允许控制特感的玩家上限除数 (上限 = 有效人类玩家总数 / 该值)", FCVAR_NOTIFY, true, 1.0, true, 16.0);
    g_cvAllowLowPopTest          = CreateConVar("l4d2_mutiny_allow_low_pop_test", "0", "人数不足除数(如1-2人)时是否允许测试普通特感反水 (不影响坦克人数门槛)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvTankMinPlayers           = CreateConVar("l4d2_mutiny_tank_min_players", "3", "允许玩家接管坦克的最低有效人类玩家数 (小于此值禁止控制坦克)", FCVAR_NOTIFY, true, 1.0, true, 32.0);
    g_cvTankMaxActive            = CreateConVar("l4d2_mutiny_tank_max_active", "1", "同时允许玩家控制坦克的数量上限 (默认1，0=禁止玩家接管坦克，无论是否允许超过特感上限均受此限制)", FCVAR_NOTIFY, true, 0.0, true, 16.0);
    g_cvTankBypassSlotLimit      = CreateConVar("l4d2_mutiny_tank_bypass_slot_limit", "1", "玩家接管坦克是否允许超过特感上限且不占用特感名额 (1=允许超过且不占名额[默认], 0=受上限限制且占用名额)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvMaxSpawns                = CreateConVar("l4d2_mutiny_max_spawns", "4", "玩家单次反水允许的最大特感死亡/复活次数 (默认4，超过后切回幸存者)", FCVAR_NOTIFY, true, 1.0, true, 20.0);
    g_cvDefaultDuration          = CreateConVar("l4d2_mutiny_default_duration", "0.0", "单次反水最长限时(秒, 0=不限时仅按最大死亡次数结束[默认])", FCVAR_NOTIFY, true, 0.0, true, 600.0);
    g_cvRespawnDelay             = CreateConVar("l4d2_mutiny_respawn_delay", "5.0", "特感阵亡后的倒计时重生秒数 (倒计时结束后自动进入灵魂态)", FCVAR_NOTIFY, true, 1.0, true, 30.0);
    g_cvRespawnRandomClass       = CreateConVar("l4d2_mutiny_respawn_random_class", "1", "特感阵亡重生后是否随机更换为不同的特感类型 (1=每次重生随机换不同特感, 0=保持原特感)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvGhostTimeout             = CreateConVar("l4d2_mutiny_ghost_timeout", "0.0", "灵魂态超过多少秒未部署触发超时处理(秒, 0=不限时[默认])", FCVAR_NOTIFY, true, 0.0, true, 180.0);
    g_cvGhostTimeoutAction       = CreateConVar("l4d2_mutiny_ghost_timeout_action", "0", "灵魂态超时处理方式 (0=自动找安全隐藏点强制部署, 1=直接召回幸存者)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvBlockAutoDeploy          = CreateConVar("l4d2_mutiny_block_auto_deploy", "1", "是否禁止引擎擅自自动部署灵魂态特感 (1=仅允许玩家自己按左键部署或超时部署)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvGhostLosCheck            = CreateConVar("l4d2_mutiny_ghost_los_check", "1", "灵魂态复活是否遵循原版视线规则 (1=处于幸存者视野内或过近时禁止复活, 0=关闭)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvGhostMinDist             = CreateConVar("l4d2_mutiny_ghost_min_dist", "180.0", "灵魂态复活时距离任意存活幸存者的最小安全距离(单位: Hammer Units, 0=不限制距离仅查视线)", FCVAR_NOTIFY, true, 0.0, true, 1000.0);
    g_cvLadderGuide              = CreateConVar("l4d2_mutiny_ladder_guide", "1", "人类扮演特感时是否显示附近可攀爬梯子/爬墙轨迹光束 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvInfectedVersusHud        = CreateConVar("l4d2_mutiny_infected_versus_hud", "1", "人类扮演特感期间是否向该客户端同步versus视觉以开启爬墙/穿墙轮廓与灵魂态界面 (回归自动还原)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvSurvivorGlow             = CreateConVar("l4d2_mutiny_survivor_glow", "1", "人类扮演特感时是否为存活生还者生成穿墙高亮轮廓(按血量变色，仅特感可见，0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvFarWarpDist              = CreateConVar("l4d2_mutiny_far_warp_dist", "1600.0", "特感距离最近存活生还者超过此距离时启用传送至附近功能(单位: Hammer Units, 0=关闭)", FCVAR_NOTIFY, true, 0.0, true, 6000.0);
    g_cvFarWarpAutoDelay         = CreateConVar("l4d2_mutiny_far_warp_auto_delay", "6.0", "特感距离过远且不在生还者视线内持续多少秒后自动传送到生还者附近(秒, 0=仅按E手动传送)", FCVAR_NOTIFY, true, 0.0, true, 60.0);
    g_cvFarWarpCooldown          = CreateConVar("l4d2_mutiny_far_warp_cooldown", "8.0", "实体化特感远距离传送后的冷却秒数(防滥用)", FCVAR_NOTIFY, true, 1.0, true, 60.0);
    g_cvGlobalCooldown           = CreateConVar("l4d2_mutiny_global_cooldown", "60.0", "玩家两次反水之间的全局冷却时间(秒)", FCVAR_NOTIFY, true, 0.0, true, 600.0);
    g_cvInfiniteDeadBeforeRescue = CreateConVar("l4d2_mutiny_revenge_infinite_dead", "1", "死亡客串玩家在被救活前是否无视最大死亡次数继续玩(仍累加计数)", FCVAR_NOTIFY, true, 0.0, true, 1.0);

    g_cvSIHpMult                 = CreateConVar("l4d2_mutiny_si_hp_mult", "1.0", "人类扮演普通特感的血量倍率 (默认1.0)", FCVAR_NOTIFY, true, 0.1, true, 3.0);
    g_cvSIDmgMult                = CreateConVar("l4d2_mutiny_si_dmg_mult", "1.0", "人类扮演普通特感对幸存者的伤害倍率 (默认1.0)", FCVAR_NOTIFY, true, 0.1, true, 2.0);
    g_cvTankHpMult               = CreateConVar("l4d2_mutiny_tank_hp_mult", "1.0", "人类接管坦克的血量倍率 (默认1.0)", FCVAR_NOTIFY, true, 0.1, true, 3.0);
    g_cvTankDmgMult              = CreateConVar("l4d2_mutiny_tank_dmg_mult", "1.0", "人类接管坦克对幸存者的伤害倍率 (默认1.0)", FCVAR_NOTIFY, true, 0.1, true, 2.0);

    g_cvSafeRoomBlockPct         = CreateConVar("l4d2_mutiny_saferoom_block_pct", "0.90", "地图推进进度超过此比例(或有人进终点安全屋)时禁止发起新反水 (0.0-1.0)", FCVAR_NOTIFY, true, 0.5, true, 1.0);

    g_cvChargerOOBProtect        = CreateConVar("l4d2_mutiny_charger_oob_protect", "1", "Charger将玩家撞飞出地图致死保护开关 (1=拦截致死并拉回安全处倒地求助)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvChargerOOBAll            = CreateConVar("l4d2_mutiny_charger_oob_all", "0", "Charger防出界保护范围 (0=仅人类反水Charger, 1=所有Charger含AI)", FCVAR_NOTIFY, true, 0.0, true, 1.0);

    g_cvBotSmartEnable           = CreateConVar("l4d2_mutiny_bot_smart_enable", "1", "原玩家被AI托管后是否启用AI智商增强 (解控支援/防发呆)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvBotSmartHeal             = CreateConVar("l4d2_mutiny_bot_smart_heal", "1", "托管AI智能回血开关 (红血吃药打针/虚血打包/优先给满足条件的队友打包)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvBotHealTeammateRange     = CreateConVar("l4d2_mutiny_bot_heal_teammate_range", "280.0", "托管AI优先给队友打医疗包的最大搜索距离", FCVAR_NOTIFY, true, 80.0, true, 800.0);
    g_cvBotPillsRedHp            = CreateConVar("l4d2_mutiny_bot_pills_red_hp", "39", "托管AI判定为红血(优先吃药/打针)的实血阈值", FCVAR_NOTIFY, true, 1.0, true, 99.0);
    g_cvBotMedkitRealHp          = CreateConVar("l4d2_mutiny_bot_medkit_real_hp", "30", "托管AI判定为虚血/低血(优先打包)的实血阈值", FCVAR_NOTIFY, true, 1.0, true, 99.0);
    g_cvJoinHint                 = CreateConVar("l4d2_mutiny_join_hint", "1", "玩家进服后是否发送一次 !mhelp 帮助提示 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvVoteEnable               = CreateConVar("l4d2_mutiny_vote_enable", "1", "是否允许玩家输入 !mvotemutiny 投票临时暂停或恢复本关反水 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvVoteRatio                = CreateConVar("l4d2_mutiny_vote_ratio", "0.60", "玩家投票临时开关反水所需的同意比例 (0.50-1.00，默认0.60)", FCVAR_NOTIFY, true, 0.50, true, 1.0);
    g_cvVoteCooldown             = CreateConVar("l4d2_mutiny_vote_cooldown", "60.0", "全房两次反水开关投票之间的冷却时间(秒)", FCVAR_NOTIFY, true, 10.0, true, 300.0);
    g_cvUpdateCheck              = CreateConVar("l4d2_mutiny_update_check", "1", "开服/换图时是否通过 SteamWorks(若已安装) 自动检测 GitHub 新版本并提醒管理员 (0=关闭, 1=开启)", FCVAR_NOTIFY, true, 0.0, true, 1.0);

    AutoExecConfig(true, "l4d2_mutiny_core");

    g_cvEnable.AddChangeHook(OnEnableCvarChanged);
    g_cvEnableCoop.AddChangeHook(OnModeEnableCvarChanged);
    g_cvEnableRealism.AddChangeHook(OnModeEnableCvarChanged);

    g_cvSbAllBotGame             = FindConVar("sb_all_bot_game");
    g_cvAllowAllBotTeam          = FindConVar("allow_all_bot_survivor_team");
    g_cvDirectorNoHumanZombies   = FindConVar("director_no_human_zombies");
    g_cvZMaxPlayerZombies        = FindConVar("z_max_player_zombies");
    g_cvMpGameMode               = FindConVar("mp_gamemode");
    g_cvSvDisableGlowSurvivors   = FindConVar("sv_disable_glow_survivors");

    g_hOptInCookie     = RegClientCookie("l4d2_mutiny_optin", "Left4Mutiny player SI opt-in preference", CookieAccess_Public);
    g_hOptInTankCookie = RegClientCookie("l4d2_mutiny_optin_tank", "Left4Mutiny player Tank opt-in preference", CookieAccess_Public);
    g_hOptInMemCache   = new StringMap();

    g_fwdOnEnableChanged   = new GlobalForward("Mutiny_OnEnableChanged", ET_Ignore, Param_Cell);
    g_fwdOnStartPre        = new GlobalForward("Mutiny_OnStartPre", ET_Event, Param_Cell, Param_Cell, Param_CellByRef, Param_FloatByRef);
    g_fwdOnStartPost       = new GlobalForward("Mutiny_OnStartPost", ET_Ignore, Param_Cell, Param_Cell, Param_Cell, Param_Float);
    g_fwdOnPreAnnounce     = new GlobalForward("Mutiny_OnPreAnnounce", ET_Ignore, Param_Cell, Param_Cell, Param_Cell, Param_Float);
    g_fwdOnEnd             = new GlobalForward("Mutiny_OnEnd", ET_Ignore, Param_Cell, Param_Cell, Param_Cell, Param_Cell);
    g_fwdOnChargerOOBSaved = new GlobalForward("Mutiny_OnChargerOOBSaved", ET_Ignore, Param_Cell, Param_Cell);
    g_fwdOnDeadRescued     = new GlobalForward("Mutiny_OnDeadRescuedWhileMutinied", ET_Ignore, Param_Cell, Param_Cell, Param_Cell, Param_Cell);

    // Events
    HookEvent("round_start",              Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("round_end",                Event_RoundEnd, EventHookMode_PostNoCopy);
    HookEvent("mission_lost",             Event_RoundEnd, EventHookMode_PostNoCopy);
    HookEvent("map_transition",           Event_RoundEnd, EventHookMode_PostNoCopy);
    HookEvent("finale_vehicle_leaving",   Event_RoundEnd, EventHookMode_PostNoCopy);
    HookEvent("player_bot_replace",       Event_PlayerBotReplace);
    HookEvent("bot_player_replace",       Event_BotPlayerReplace);
    HookEvent("player_team",              Event_PlayerTeam);
    HookEvent("player_spawn",             Event_PlayerSpawn);
    HookEvent("player_death",             Event_PlayerDeath);
    HookEvent("survivor_rescued",         Event_SurvivorRescued);
    HookEvent("defibrillator_used",       Event_DefibUsed);
    HookEvent("player_entered_checkpoint",Event_EnteredCheckpoint);
    HookEvent("player_left_start_area",   Event_LeftStartArea, EventHookMode_PostNoCopy);
    HookEvent("player_left_safe_area",    Event_LeftStartArea, EventHookMode_PostNoCopy);
    HookEvent("charger_carry_start",      Event_ChargerImpact);
    HookEvent("charger_impact",           Event_ChargerImpact);

    // Commands
    RegConsoleCmd("sm_mhelp",             Cmd_MutinyHelp,     "查看反水娱乐帮助");
    RegConsoleCmd("sm_mutinyhelp",        Cmd_MutinyHelp,     "查看反水娱乐帮助");
    RegConsoleCmd("sm_mutiny_help",       Cmd_MutinyHelp,     "查看反水娱乐帮助");
    RegConsoleCmd("sm_mmenu",             Cmd_OpenMainMenu,   "打开反水娱乐功能菜单");
    RegConsoleCmd("sm_mpref",             Cmd_OpenPrefMenu,   "打开个人意愿设置");
    RegConsoleCmd("sm_mopt",              Cmd_OpenPrefMenu,   "打开个人意愿设置");
    RegConsoleCmd("sm_mutinyopt",         Cmd_OpenPrefMenu,   "打开个人意愿设置");
    RegConsoleCmd("sm_mback",             Cmd_ReturnNow,      "提前结束反水返回幸存者阵营");
    RegConsoleCmd("sm_mvotemutiny",       Cmd_VoteMutinyToggle, "发起投票临时暂停或恢复本关反水功能");
    RegConsoleCmd("sm_mutiny_force_turn", Cmd_AdminForceTurn, "强制将指定玩家变为特感或坦克");
    RegConsoleCmd("sm_mforceturn",        Cmd_AdminForceTurn, "强制将指定玩家变为特感或坦克");
    RegConsoleCmd("sm_mutiny_force_back", Cmd_AdminForceBack, "强制将反水玩家召回幸存者阵营");
    RegConsoleCmd("sm_mforceback",        Cmd_AdminForceBack, "强制将反水玩家召回幸存者阵营");
    RegConsoleCmd("sm_mutiny_toggle",     Cmd_AdminToggle,    "开启或关闭反水娱乐插件");
    RegConsoleCmd("sm_mtoggle",           Cmd_AdminToggle,    "开启或关闭反水娱乐插件");
    RegConsoleCmd("sm_mutiny_reload",     Cmd_AdminReloadAll, "重载反水娱乐插件与配置");
    RegConsoleCmd("sm_mreload",           Cmd_AdminReloadAll, "重载反水娱乐插件与配置");

    AddCommandListener(Listener_AdminChatSay, "say");
    AddCommandListener(Listener_AdminChatSay, "say_team");

    for (int i = 1; i <= MaxClients; i++)
    {
        g_bOptIn[i] = true;
        g_bOptInTank[i] = true;
        g_bOptInLoaded[i] = false;
        g_bJoinNotified[i] = false;
        g_iSurvGlowEntRef[i] = INVALID_ENT_REFERENCE;
        if (IsClientInGame(i))
        {
            OnClientPutInServer(i);
        }
    }

    g_bRoundActive = true;
    g_hThinkTimer = CreateTimer(0.35, Timer_CoreThink, _, TIMER_REPEAT);
}

public void OnPluginEnd()
{
    delete g_hThinkTimer;
    if (IsServerProcessing())
    {
        DestroyAllSurvivorGlows();
        RecallAllMutinied(MutinyReturn_RoundEnd, true);
        RestoreAllClientsGameMode();
    }
    RestoreServerProtection();
}

public void OnMapStart()
{
    g_bRoundActive = true;
    g_bSafeRoomRecalled = false;
    g_bTeamLeftSafeAreaFallback = false;
    g_bHasRoundStartOrigin = false;
    g_bChapterVotePaused = false;
    g_fNextVoteTime = 0.0;
    g_iBeamSprite = PrecacheModel(LADDER_BEAM_SPRITE, true);
    g_iCachedLadderCount = 0;
    g_fNextLadderDrawTime = 0.0;
    CreateTimer(1.5, Timer_CacheMapLadders, _, TIMER_FLAG_NO_MAPCHANGE);
    CreateTimer(1.5, Timer_CheckStrandedPlayers, _, TIMER_FLAG_NO_MAPCHANGE);
    CreateTimer(4.0, Timer_CheckStrandedPlayers, _, TIMER_FLAG_NO_MAPCHANGE);
    ScheduleGitHubUpdateCheck();
}

// Left 4 DHooks Direct v1.167+: fired once Left4DHooks's own OnMapStart is ready
public void L4D_OnLeft4DHooks_OnMapStart()
{
    if (g_iCachedLadderCount == 0)
    {
        CacheMapLadders();
    }
}

public void OnMapEnd()
{
    g_bRoundActive = false;
    g_iCachedLadderCount = 0;
    DestroyAllSurvivorGlows();
    RestoreAllClientsGameMode();
    ResetAllStates(true);
    RestoreServerProtection();
}

public void OnClientConnected(int client)
{
    g_bOptIn[client] = true;
    g_bOptInTank[client] = true;
    g_bOptInLoaded[client] = false;
    g_bJoinNotified[client] = false;
    g_bPendingTransitionRecover[client] = false;
}

public void OnClientPutInServer(int client)
{
    ResetClientState(client);
    g_iAdminForceTargetUid[client] = 0;
    SDKHook(client, SDKHook_OnTakeDamage, Hook_OnTakeDamage);

    if (!IsFakeClient(client))
    {
        LoadClientOptInPreferences(client);
        if (!g_bJoinNotified[client])
        {
            CreateTimer(6.0, Timer_SendJoinHelpHint, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
        }
        if (g_bPendingTransitionRecover[client] || GetClientTeam(client) == MUTINY_TEAM_INFECTED)
        {
            CreateTimer(1.2, Timer_RecoverClientAfterLoad, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
        }
    }
}

public Action Timer_SendJoinHelpHint(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client) || !IsCoreModeActive())
    {
        return Plugin_Stop;
    }

    if (!g_bOptInLoaded[client])
    {
        LoadClientOptInPreferences(client);
    }

    g_bJoinNotified[client] = true;
    char siState[64], tankState[64];
    FormatEx(siState, sizeof(siState), "%T", g_bOptIn[client] ? "State_OnColor" : "State_OffColor", client);
    FormatEx(tankState, sizeof(tankState), "%T", g_bOptInTank[client] ? "State_OnColor" : "State_OffColor", client);
    Mutiny_PrintToChatTag(client, "%t", "Core_JoinPrefNotice", siState, tankState);

    if (g_cvJoinHint.BoolValue)
    {
        Mutiny_PrintToChatTag(client, "%t", "Core_JoinHelpHint");
    }
    NotifyAdminIfUpdateAvailable(client);
    return Plugin_Stop;
}

public void OnClientAuthorized(int client, const char[] auth)
{
    if (client <= 0 || client > MaxClients || !IsClientConnected(client) || IsFakeClient(client))
    {
        return;
    }
    if (!g_bOptInLoaded[client])
    {
        LoadClientOptInPreferences(client);
    }
}

public void OnClientCookiesCached(int client)
{
    if (client <= 0 || client > MaxClients || !IsClientConnected(client) || IsFakeClient(client))
    {
        return;
    }
    LoadClientOptInPreferences(client);
}

bool GetOptInPlayerKey(int client, char[] key, int maxlen)
{
    if (client <= 0 || client > MaxClients || !IsClientConnected(client) || IsFakeClient(client))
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
    return false;
}

void LoadClientOptInPreferences(int client)
{
    if (client <= 0 || client > MaxClients || !IsClientConnected(client) || IsFakeClient(client))
    {
        return;
    }

    bool loadedFromCookie = false;
    if (AreClientCookiesCached(client))
    {
        char val[8];
        if (g_hOptInCookie != null)
        {
            GetClientCookie(client, g_hOptInCookie, val, sizeof(val));
            if (val[0] != '\0')
            {
                g_bOptIn[client] = (StringToInt(val) != 0);
                loadedFromCookie = true;
            }
        }
        val[0] = '\0';
        if (g_hOptInTankCookie != null)
        {
            GetClientCookie(client, g_hOptInTankCookie, val, sizeof(val));
            if (val[0] != '\0')
            {
                g_bOptInTank[client] = (StringToInt(val) != 0);
                loadedFromCookie = true;
            }
        }
        g_bOptInLoaded[client] = true;
    }

    if (!loadedFromCookie && g_hOptInMemCache != null)
    {
        char key[64];
        int packed = 0;
        if (GetOptInPlayerKey(client, key, sizeof(key)) && g_hOptInMemCache.GetValue(key, packed))
        {
            g_bOptIn[client] = ((packed & 1) != 0);
            g_bOptInTank[client] = ((packed & 2) != 0);
            g_bOptInLoaded[client] = true;
        }
    }
}

void SaveClientOptInPreferences(int client)
{
    if (client <= 0 || client > MaxClients || !IsClientConnected(client) || IsFakeClient(client))
    {
        return;
    }
    g_bOptInLoaded[client] = true;

    if (AreClientCookiesCached(client))
    {
        if (g_hOptInCookie != null)
        {
            SetClientCookie(client, g_hOptInCookie, g_bOptIn[client] ? "1" : "0");
        }
        if (g_hOptInTankCookie != null)
        {
            SetClientCookie(client, g_hOptInTankCookie, g_bOptInTank[client] ? "1" : "0");
        }
    }

    if (g_hOptInMemCache != null)
    {
        char key[64];
        if (GetOptInPlayerKey(client, key, sizeof(key)))
        {
            int packed = (g_bOptIn[client] ? 1 : 0) | (g_bOptInTank[client] ? 2 : 0);
            g_hOptInMemCache.SetValue(key, packed);
        }
    }
}

public void OnClientDisconnect(int client)
{
    DestroySurvivorGlowFor(client);
    CleanupOwnedTankRocks(client);
    g_bSpoofedVersusMode[client] = false;
    g_bOptInLoaded[client] = false;
    g_bJoinNotified[client] = false;
    g_bPendingTransitionRecover[client] = false;
    if (g_bIsMutinied[client])
    {
        MutinyReason reason = g_eReason[client];
        int deaths = g_iDeathCount[client];
        ClearClientTimers(client);
        g_bIsMutinied[client] = false;
        g_bReturning[client] = false;
        g_bWasDeadUnrescued[client] = false;
        g_iOwnedBotUserId[client] = 0;

        Call_StartForward(g_fwdOnEnd);
        Call_PushCell(client);
        Call_PushCell(reason);
        Call_PushCell(MutinyReturn_Disconnect);
        Call_PushCell(deaths);
        Call_Finish();

        CheckAndRestoreProtection();
    }
    ResetClientState(client);
}

// ============================================================================
// Game Events
// ============================================================================
public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    g_bRoundActive = true;
    g_bSafeRoomRecalled = false;
    g_bTeamLeftSafeAreaFallback = false;
    g_bHasRoundStartOrigin = false;
    DestroyAllSurvivorGlows();
    RestoreAllClientsGameMode();
    ResetAllStates(false);
    RestoreServerProtection();
    g_iCachedLadderCount = 0;
    g_fNextLadderDrawTime = 0.0;
    CreateTimer(1.5, Timer_CacheMapLadders, _, TIMER_FLAG_NO_MAPCHANGE);
    CreateTimer(1.5, Timer_CheckStrandedPlayers, _, TIMER_FLAG_NO_MAPCHANGE);
    CreateTimer(4.0, Timer_CheckStrandedPlayers, _, TIMER_FLAG_NO_MAPCHANGE);
}

public void Event_LeftStartArea(Event event, const char[] name, bool dontBroadcast)
{
    g_bTeamLeftSafeAreaFallback = true;
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    g_bRoundActive = false;
    DestroyAllSurvivorGlows();
    bool isMapTransition = StrEqual(name, "map_transition", false);
    CleanupAllMutiniedOnRoundEnd(isMapTransition);
}

public void Event_PlayerBotReplace(Event event, const char[] name, bool dontBroadcast)
{
    int player = GetClientOfUserId(event.GetInt("player"));
    int bot    = GetClientOfUserId(event.GetInt("bot"));
    if (player > 0 && player <= MaxClients)
    {
        DestroySurvivorGlowFor(player);
    }
    if (player > 0 && bot > 0 && g_bExpectingBotReplace[player])
    {
        g_bExpectingBotReplace[player] = false;
        g_iOwnedBotUserId[player] = GetClientUserId(bot);
    }
}

public void Event_BotPlayerReplace(Event event, const char[] name, bool dontBroadcast)
{
    int bot = GetClientOfUserId(event.GetInt("bot"));
    if (bot > 0 && bot <= MaxClients)
    {
        DestroySurvivorGlowFor(bot);
    }
}

public void Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    int client  = GetClientOfUserId(event.GetInt("userid"));
    int team    = event.GetInt("team");
    int oldteam = event.GetInt("oldteam");

    if (client <= 0 || client > MaxClients)
    {
        return;
    }

    if (oldteam == MUTINY_TEAM_SURVIVOR && team != MUTINY_TEAM_SURVIVOR)
    {
        DestroySurvivorGlowFor(client);
    }
    if (oldteam == MUTINY_TEAM_INFECTED && team != MUTINY_TEAM_INFECTED && !IsFakeClient(client))
    {
        DestroyAllSurvivorGlows();
    }
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
    int userid = event.GetInt("userid");
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) == MUTINY_TEAM_INFECTED)
    {
        // Player materialized from ghost or spawned as SI/Tank -> stop ghost timeout & apply HP mult
        delete g_hGhostTimer[client];
        RequestFrame(Frame_ApplyInfectedHealth, userid);
    }
}

public void Frame_ApplyInfectedHealth(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client))
    {
        return;
    }
    if (GetEntProp(client, Prop_Send, "m_isGhost") == 1)
    {
        return;
    }
    if (g_bHpScaledThisLife[client])
    {
        return;
    }
    g_bHpScaledThisLife[client] = true;

    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    float mult = (zc == MUTINY_ZC_TANK) ? g_cvTankHpMult.FloatValue : g_cvSIHpMult.FloatValue;

    if (zc == MUTINY_ZC_TANK && g_iTankOrigMaxHp[client] <= 0)
    {
        int origMax = GetEntProp(client, Prop_Data, "m_iMaxHealth");
        if (origMax <= 0) origMax = GetClientHealth(client);
        g_iTankOrigMaxHp[client] = origMax;
    }

    if (FloatAbs(mult - 1.0) > 0.01)
    {
        int curHp = GetClientHealth(client);
        int maxHp = GetEntProp(client, Prop_Data, "m_iMaxHealth");
        int newHp = RoundToCeil(float(curHp) * mult);
        int newMax = RoundToCeil(float(maxHp) * mult);
        if (newHp < 1) newHp = 1;
        if (newMax < newHp) newMax = newHp;
        SetEntProp(client, Prop_Data, "m_iMaxHealth", newMax);
        SetEntityHealth(client, newHp);
    }
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    int userid = event.GetInt("userid");
    int client = GetClientOfUserId(userid);

    if (Mutiny_IsValidClient(client) && GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        DestroySurvivorGlowFor(client);
    }

    // If a hosted Survivor Bot dies while its human owner is mutinied, mark the owner as dead-unrescued
    // so returning (including admin force-all-back) preserves their dead/rescue state instead of resurrecting!
    if (Mutiny_IsValidClient(client) && IsFakeClient(client) && GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (g_bIsMutinied[i] && g_iOwnedBotUserId[i] == userid)
            {
                g_bWasDeadUnrescued[i] = true;
                break;
            }
        }
        return;
    }

    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED)
    {
        return;
    }

    if (g_bSuppressNextSIDeath[client])
    {
        g_bSuppressNextSIDeath[client] = false;
        return;
    }

    delete g_hGhostTimer[client];
    g_bHpScaledThisLife[client] = false;
    g_iDeathCount[client]++;

    // Tank takeover ends as soon as the Tank dies
    if (g_eReason[client] == MutinyReason_TankTakeOver)
    {
        RequestFrame(Frame_ReturnAfterDeath, userid);
        return;
    }

    // Rule 11: Dead survivor not yet rescued -> ignore max spawns, keep counting and respawn as Ghost
    if (g_bWasDeadUnrescued[client] && g_cvInfiniteDeadBeforeRescue.BoolValue)
    {
        StartRespawnCountdown(client);
        return;
    }

    // Rule 7 & Rule 10: Check max spawns limit
    if (g_iDeathCount[client] >= g_iMaxSpawns[client])
    {
        RequestFrame(Frame_ReturnAfterDeath, userid);
        return;
    }

    StartRespawnCountdown(client);
}

void StartRespawnCountdown(int client)
{
    delete g_hRespawnTimer[client];
    int secs = RoundToCeil(g_cvRespawnDelay.FloatValue);
    if (secs < 1) secs = 1;
    g_iRespawnCountdown[client] = secs;

    ShowRespawnCountdownText(client, secs);
    g_hRespawnTimer[client] = CreateTimer(1.0, Timer_RespawnCountdownTick, GetClientUserId(client), TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

void ShowRespawnCountdownText(int client, int secsLeft)
{
    if (g_bWasDeadUnrescued[client] && g_cvInfiniteDeadBeforeRescue.BoolValue)
    {
        PrintCenterText(client, "%T", "Core_RespawnCenterDead", client, secsLeft, g_iDeathCount[client]);
        Mutiny_PrintHintText(client, "%t", "Core_RespawnHintDead", secsLeft);
    }
    else
    {
        int left = g_iMaxSpawns[client] - g_iDeathCount[client];
        PrintCenterText(client, "%T", "Core_RespawnCenterLeft", client, secsLeft, left);
        Mutiny_PrintHintText(client, "%t", "Core_RespawnHintLeft", g_iDeathCount[client], g_iMaxSpawns[client], secsLeft);
    }
}

public Action Timer_RespawnCountdownTick(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Stop;
    }

    if (!g_bIsMutinied[client] || g_bReturning[client] || !g_bRoundActive || g_bSafeRoomRecalled || GetClientTeam(client) != MUTINY_TEAM_INFECTED)
    {
        g_hRespawnTimer[client] = null;
        return Plugin_Stop;
    }

    g_iRespawnCountdown[client]--;
    if (g_iRespawnCountdown[client] > 0)
    {
        ShowRespawnCountdownText(client, g_iRespawnCountdown[client]);
        return Plugin_Continue;
    }

    g_hRespawnTimer[client] = null;

    int prevClass = g_iTargetClass[client];
    int nextClass = prevClass;
    if (g_cvRespawnRandomClass.BoolValue || nextClass < MUTINY_ZC_SMOKER || nextClass > MUTINY_ZC_CHARGER)
    {
        nextClass = PickDifferentZombieClass(prevClass);
    }
    g_iTargetClass[client] = nextClass;

    EnterGhostStateSafely(client, nextClass);
    return Plugin_Stop;
}

int PickDifferentZombieClass(int excludeClass)
{
    int pool[6];
    int count = 0;
    for (int zc = MUTINY_ZC_SMOKER; zc <= MUTINY_ZC_CHARGER; zc++)
    {
        if (zc != excludeClass)
        {
            pool[count++] = zc;
        }
    }
    if (count <= 0)
    {
        return GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
    }
    return pool[GetRandomInt(0, count - 1)];
}

void EnterGhostStateSafely(int client, int zc)
{
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client] || GetClientTeam(client) != MUTINY_TEAM_INFECTED)
    {
        return;
    }

    if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
    {
        zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        g_iTargetClass[client] = zc;
    }

    g_bHpScaledThisLife[client] = false;
    g_bAllowPluginMaterialize[client] = false;
    g_fGhostEnterTime[client] = GetGameTime();
    g_fNextGhostAttack[client] = g_fGhostEnterTime[client] + 0.45;

    // Pre-set valid SI zombieClass & clear stale ability before entering STATE_GHOST so engine never sees Survivor class (9)
    CleanupCustomAbility(client);
    SetEntProp(client, Prop_Send, "m_zombieClass", zc);

    // L4D_State_Transition(STATE_GHOST) works on DEAD/OBSERVER infected (unlike L4D_BecomeGhost which requires alive!)
    L4D_State_Transition(client, STATE_GHOST);
    SafeSetInfectedClass(client, zc);
    SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);
    SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
    SetClientViewEntity(client, client);

    // Teleport Ghost to a valid, hull-clear, NavMesh-reachable position near an alive survivor
    float spawnPos[3];
    int refSurvivor = FindRandomAliveSurvivor();
    if (FindGhostSpawnNearSurvivor(refSurvivor, zc, spawnPos, true))
    {
        TeleportEntity(client, spawnPos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
    }

    char zName[32];
    Mutiny_GetZombieName(zc, zName, sizeof(zName));
    Mutiny_PrintHintText(client, "%t", "Core_GhostControlHint", zName);

    StartGhostTimeoutTimer(client);

    // Verify 0.25s later that client actually entered Ghost state (retry once if engine dropped it)
    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(client));
    dp.WriteCell(zc);
    CreateTimer(0.25, Timer_VerifyGhostState, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

public Action Timer_VerifyGhostState(Handle timer, DataPack dp)
{
    dp.Reset();
    int client = GetClientOfUserId(dp.ReadCell());
    int zc = dp.ReadCell();

    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client] || GetClientTeam(client) != MUTINY_TEAM_INFECTED)
    {
        return Plugin_Stop;
    }

    if (!IsPlayerAlive(client))
    {
        CleanupCustomAbility(client);
        SetEntProp(client, Prop_Send, "m_zombieClass", zc);
        L4D_State_Transition(client, STATE_GHOST);
        SafeSetInfectedClass(client, zc);
        SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);
        SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
        SetClientViewEntity(client, client);
        g_fGhostEnterTime[client] = GetGameTime();
        g_fNextGhostAttack[client] = g_fGhostEnterTime[client] + 0.45;
    }

    // Ensure Ghost did not end up stuck inside a wall or in an unreachable room on custom maps
    if (IsPlayerAlive(client) && GetEntProp(client, Prop_Send, "m_isGhost") == 1 && IsClientStuckOrUnreachable(client, 2600.0))
    {
        float safePos[3];
        int refSurvivor = FindRandomAliveSurvivor();
        if (FindGhostSpawnNearSurvivor(refSurvivor, zc, safePos, true))
        {
            TeleportEntity(client, safePos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
        }
        else if (g_bHasNativeWarpStuck)
        {
            L4D_WarpToValidPositionIfStuck(client);
        }
    }
    return Plugin_Stop;
}

public Action Timer_VerifyTankNotStuck(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client))
    {
        return Plugin_Stop;
    }
    if (GetEntProp(client, Prop_Send, "m_zombieClass") != MUTINY_ZC_TANK)
    {
        return Plugin_Stop;
    }

    if (IsClientStuckOrUnreachable(client, 3000.0))
    {
        float safePos[3];
        int refSurvivor = FindBestAliveTeammateForTeleport(0);
        if (refSurvivor <= 0)
        {
            refSurvivor = FindRandomAliveSurvivor();
        }
        if (FindGhostSpawnNearSurvivor(refSurvivor, MUTINY_ZC_TANK, safePos, false)
            || FindGhostSpawnNearSurvivor(refSurvivor, MUTINY_ZC_TANK, safePos, true))
        {
            TeleportEntity(client, safePos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
            Mutiny_PrintHintText(client, "%t", "Core_TankSpawnMovedHint");
        }
        else if (g_bHasNativeWarpStuck)
        {
            L4D_WarpToValidPositionIfStuck(client);
        }
    }
    return Plugin_Stop;
}

public Action L4D_OnTryOfferingTankBot(int tank_index, bool &enterStasis)
{
    // Because we set director_no_human_zombies 0 while human SI exist on Team 3,
    // the engine would otherwise try to hijack/stasis/kick AI Tank bots to offer them
    // to existing Team 3 SI players. Block engine offering and let l4d2_mutiny_tank manage Tanks.
    if (IsCoreModeActive())
    {
        enterStasis = false;
        return Plugin_Handled;
    }
    return Plugin_Continue;
}

public Action L4D_OnSpawnTank(const float vecPos[3], const float vecAng[3])
{
    if (IsCoreModeActive() && GetActiveMutinyCount() > 0)
    {
        EnsureTeam3SlotHeadroom(1);
    }
    return Plugin_Continue;
}

public Action L4D_OnMaterializeFromGhostPre(int client)
{
    if (!g_cvEnable.BoolValue)
    {
        return Plugin_Continue;
    }
    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client])
    {
        return Plugin_Continue;
    }
    // Allow explicit plugin-triggered materialize (Left-click handler, Direct mode, or Ghost timeout auto-deploy)
    if (g_bAllowPluginMaterialize[client])
    {
        g_bAllowPluginMaterialize[client] = false;
        return Plugin_Continue;
    }
    // Block unwanted engine auto-deploy when player is NOT intentionally pressing Left-Click (IN_ATTACK)
    if (g_cvBlockAutoDeploy.BoolValue)
    {
        if ((GetClientButtons(client) & IN_ATTACK) == 0 || (GetGameTime() - g_fGhostEnterTime[client]) < 0.45)
        {
            return Plugin_Handled;
        }
    }
    // Enforce vanilla line-of-sight & distance spawn rules even if engine tries to materialize natively
    if (g_cvGhostLosCheck.BoolValue)
    {
        char blockMsg[128];
        if (CheckGhostSpawnVisibility(client, blockMsg, sizeof(blockMsg)) != 0)
        {
            PrintHintText(client, "%s", blockMsg);
            return Plugin_Handled;
        }
    }
    return Plugin_Continue;
}

/**
 * Check vanilla-style Ghost spawn restrictions:
 * - Return 0: OK to materialize
 * - Return 1: Too close to an alive survivor
 * - Return 2: In line-of-sight (FOV + unobstructed ray) of an alive survivor
 */
public void Frame_ReturnAfterDeath(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    MutinyReturnReason r = (g_eReason[client] == MutinyReason_TankTakeOver) ? MutinyReturn_TankDead : MutinyReturn_MaxSpawns;
    ReturnClientToSurvivor(client, r);
}

public void Event_SurvivorRescued(Event event, const char[] name, bool dontBroadcast)
{
    int victim = GetClientOfUserId(event.GetInt("victim"));
    HandleRescuedBotCheck(victim);
}

public void Event_DefibUsed(Event event, const char[] name, bool dontBroadcast)
{
    int subject = GetClientOfUserId(event.GetInt("subject"));
    HandleRescuedBotCheck(subject);
}

void HandleRescuedBotCheck(int rescuedEntity)
{
    if (!Mutiny_IsValidClient(rescuedEntity))
    {
        return;
    }
    int rescuedUserId = GetClientUserId(rescuedEntity);

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i] || !g_bWasDeadUnrescued[i])
        {
            continue;
        }
        // Match either our tracked bot OR an unowned newly rescued bot if none was bound
        bool matched = (g_iOwnedBotUserId[i] == rescuedUserId);
        if (!matched && g_iOwnedBotUserId[i] == 0 && IsFakeClient(rescuedEntity)
            && !IsBotOwnedByAnyone(rescuedUserId) && !IsBotOwnedByIdleHuman(rescuedEntity, i))
        {
            matched = true;
            g_iOwnedBotUserId[i] = rescuedUserId;
        }
        if (matched)
        {
            // Rule 10: Mark rescued! AI temporarily holds body until SI deaths exceed maxSpawns
            g_bWasDeadUnrescued[i] = false;
            Mutiny_PrintToChatAllTag("%t", "Rescued_While_Mutiny", i, g_iDeathCount[i], g_iMaxSpawns[i]);

            Call_StartForward(g_fwdOnDeadRescued);
            Call_PushCell(i);
            Call_PushCell(rescuedEntity);
            Call_PushCell(g_iDeathCount[i]);
            Call_PushCell(g_iMaxSpawns[i]);
            Call_Finish();

            // If client is currently dead or still a ghost AND already exceeded max spawns, return promptly
            if (g_iDeathCount[i] >= g_iMaxSpawns[i])
            {
                if (!IsPlayerAlive(i) || (GetClientTeam(i) == MUTINY_TEAM_INFECTED && GetEntProp(i, Prop_Send, "m_isGhost") == 1))
                {
                    ReturnClientToSurvivor(i, MutinyReturn_MaxSpawns);
                }
                else
                {
                    Mutiny_PrintHintText(i, "%t", "Core_RescuedLastLifeHint");
                }
            }
            break;
        }
    }
}

public void Event_EnteredCheckpoint(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_bRoundActive || GetActiveMutinyCount() <= 0)
    {
        return;
    }
    RequestFrame(Frame_CheckSafeRoomRecall);
}

public void Frame_CheckSafeRoomRecall(any data)
{
    if (!g_bRoundActive || g_bSafeRoomRecalled || GetActiveMutinyCount() <= 0)
    {
        return;
    }
    if (AreAllAliveSurvivorsInLastCheckpoint())
    {
        g_bSafeRoomRecalled = true;
        RecallAllMutinied(MutinyReturn_SafeRoomAllIn, false);
    }
}

public void Event_ChargerImpact(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_cvChargerOOBProtect.BoolValue)
    {
        return;
    }
    int charger = GetClientOfUserId(event.GetInt("userid"));
    int victim  = GetClientOfUserId(event.GetInt("victim"));
    if (!Mutiny_IsValidClient(victim) || GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR)
    {
        return;
    }
    if (!g_cvChargerOOBAll.BoolValue)
    {
        if (!Mutiny_IsValidHuman(charger) || !g_bIsMutinied[charger])
        {
            return;
        }
    }
    g_fLastChargedTime[victim] = GetGameTime();
    g_iLastChargerUserId[victim] = (charger > 0) ? GetClientUserId(charger) : 0;
    if (g_bHasSafePos[victim])
    {
        g_vChargerSafePos[victim] = g_vLastSafePos[victim];
    }
    else
    {
        GetClientAbsOrigin(victim, g_vChargerSafePos[victim]);
    }
}

// ============================================================================
// Damage Hook: Entertainment Balance + Charger OOB Safe-Incap Protection
// ============================================================================
public Action Hook_OnTakeDamage(int victim, int &attacker, int &inflictor, float &damage, int &damagetype)
{
    if (!g_cvEnable.BoolValue || !Mutiny_IsValidClient(victim))
    {
        return Plugin_Continue;
    }

    // 1. Charger Out-of-Bounds / Ring-Out Lethal Fall Protection
    if (g_cvChargerOOBProtect.BoolValue && GetClientTeam(victim) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(victim))
    {
        if (!L4D_IsPlayerIncapacitated(victim) && (GetGameTime() - g_fLastChargedTime[victim]) <= 6.5)
        {
            bool isPitOrFall = ((damagetype & DMG_FALL) != 0);
            if (!isPitOrFall && inflictor > MaxClients && IsValidEntity(inflictor))
            {
                char cls[32];
                GetEntityClassname(inflictor, cls, sizeof(cls));
                if (StrEqual(cls, "trigger_hurt"))
                {
                    isPitOrFall = true;
                }
            }

            if (isPitOrFall)
            {
                if (g_bPendingOOBSave[victim])
                {
                    damage = 0.0;
                    return Plugin_Handled;
                }

                int totalHp = GetClientHealth(victim) + L4D_GetPlayerTempHealth(victim);
                if (damage >= float(totalHp) || damage >= 200.0)
                {
                    // Intercept lethal ring-out: defer TeleportEntity + incap to next frame (NEVER teleport inside trigger_hurt OnTakeDamage!)
                    int charger = GetClientOfUserId(g_iLastChargerUserId[victim]);
                    g_fLastChargedTime[victim] = 0.0;
                    g_iLastChargerUserId[victim] = 0;
                    g_bPendingOOBSave[victim] = true;

                    float safePos[3];
                    safePos = g_vChargerSafePos[victim];

                    DataPack dp = new DataPack();
                    dp.WriteCell(GetClientUserId(victim));
                    dp.WriteFloat(safePos[0]);
                    dp.WriteFloat(safePos[1]);
                    dp.WriteFloat(safePos[2]);
                    RequestFrame(Frame_SafeIncapVictim, dp);

                    Mutiny_PrintToChatAllTag("%t", "Charger_OOB_Saved", victim);

                    Call_StartForward(g_fwdOnChargerOOBSaved);
                    Call_PushCell(victim);
                    Call_PushCell(charger);
                    Call_Finish();

                    damage = 0.0;
                    return Plugin_Handled;
                }
            }
        }
    }

    // 2. Entertainment Damage Scaling for Mutinied Human SI & Tank
    if (GetClientTeam(victim) == MUTINY_TEAM_SURVIVOR && Mutiny_IsValidHuman(attacker) && g_bIsMutinied[attacker])
    {
        if (GetClientTeam(attacker) == MUTINY_TEAM_INFECTED)
        {
            int zc = GetEntProp(attacker, Prop_Send, "m_zombieClass");
            float mult = (zc == MUTINY_ZC_TANK) ? g_cvTankDmgMult.FloatValue : g_cvSIDmgMult.FloatValue;
            if (FloatAbs(mult - 1.0) > 0.01)
            {
                damage *= mult;
                return Plugin_Changed;
            }
        }
    }

    return Plugin_Continue;
}

public void Frame_SafeIncapVictim(DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    float safePos[3];
    safePos[0] = dp.ReadFloat();
    safePos[1] = dp.ReadFloat();
    safePos[2] = dp.ReadFloat();
    delete dp;

    int victim = GetClientOfUserId(userid);
    if (victim > 0 && victim <= MaxClients)
    {
        g_bPendingOOBSave[victim] = false;
    }
    if (!g_bRoundActive || !Mutiny_IsValidClient(victim) || GetClientTeam(victim) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(victim))
    {
        return;
    }

    if (FindValidatedSafePos(victim, safePos))
    {
        float zeroVel[3] = {0.0, 0.0, 0.0};
        TeleportEntity(victim, safePos, NULL_VECTOR, zeroVel);
    }

    if (L4D_IsPlayerIncapacitated(victim))
    {
        return;
    }
    // If victim is Black-and-White (third strike), temporarily step back revive count so 5 dmg incaps instead of killing
    if (GetEntProp(victim, Prop_Send, "m_bIsOnThirdStrike") == 1)
    {
        int rev = GetEntProp(victim, Prop_Send, "m_currentReviveCount");
        if (rev > 0)
        {
            SetEntProp(victim, Prop_Send, "m_currentReviveCount", rev - 1);
        }
        SetEntProp(victim, Prop_Send, "m_bIsOnThirdStrike", 0);
    }
    // Clear temp health and set real HP to 1, then apply 5 generic dmg to trigger native incap cleanly
    SetEntPropFloat(victim, Prop_Send, "m_healthBuffer", 0.0);
    SetEntityHealth(victim, 1);
    SDKHooks_TakeDamage(victim, 0, 0, 5.0, DMG_GENERIC);
}

// ============================================================================
// Periodic Core Think: SafePos Cache, SafeRoom Check, Hosted Bot Smart AI
// ============================================================================
public Action Timer_CoreThink(Handle timer)
{
    if (!IsCoreModeActive() || !g_bRoundActive || !L4D_HasMapStarted())
    {
        return Plugin_Continue;
    }

    float now = GetGameTime();

    // 0. Record initial survivor start position once per round (custom-map fallback when safe area / flow is missing)
    if (!g_bHasRoundStartOrigin)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(i))
            {
                GetClientAbsOrigin(i, g_vRoundStartOrigin);
                g_bHasRoundStartOrigin = true;
                break;
            }
        }
    }

    // 1. Update safe positions for alive grounded survivors (for Charger OOB protection)
    if (g_cvChargerOOBProtect.BoolValue)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
            {
                continue;
            }
            if ((GetEntityFlags(i) & FL_ONGROUND) && !L4D_IsPlayerIncapacitated(i) && !IsPlayerPinnedOrHanging(i))
            {
                // Do not overwrite safe spot while recently being charged
                if ((now - g_fLastChargedTime[i]) > 2.0)
                {
                    GetClientAbsOrigin(i, g_vLastSafePos[i]);
                    g_bHasSafePos[i] = true;
                }
            }
        }
    }

    // 1.5 Self-healing guard: recover any human player stranded on Team 3 (or mid-return across map_transition)
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        if (g_bIsMutinied[i] || g_bReturning[i])
        {
            g_fStrandedTeam3Since[i] = 0.0;
            continue;
        }
        int team = GetClientTeam(i);
        if (team == MUTINY_TEAM_INFECTED || (g_bPendingTransitionRecover[i] && team != MUTINY_TEAM_SURVIVOR))
        {
            if (g_fStrandedTeam3Since[i] <= 0.0)
            {
                g_fStrandedTeam3Since[i] = now;
            }
            else if ((now - g_fStrandedTeam3Since[i]) >= 1.5 && now >= g_fNextStrandedRecover[i])
            {
                g_fNextStrandedRecover[i] = now + 2.5;
                RecoverStrandedClientToSurvivor(i, true);
            }
        }
        else
        {
            g_fStrandedTeam3Since[i] = 0.0;
            if (team == MUTINY_TEAM_SURVIVOR)
            {
                g_bPendingTransitionRecover[i] = false;
            }
        }
    }

    int active = GetActiveMutinyCount();
    if (active <= 0)
    {
        DestroyAllSurvivorGlows();
        return Plugin_Continue;
    }

    // 2. Check if all alive survivors entered the final saferoom -> recall all mutinied players
    if (!g_bSafeRoomRecalled && AreAllAliveSurvivorsInLastCheckpoint())
    {
        g_bSafeRoomRecalled = true;
        RecallAllMutinied(MutinyReturn_SafeRoomAllIn, false);
        return Plugin_Continue;
    }

    // 2.5 Update per-team through-wall Survivor highlight glows (visible ONLY to active Team 3 human Infected)
    if (g_cvSurvivorGlow.BoolValue && HasActiveTeam3MutinyHuman())
    {
        UpdateAllSurvivorGlows();
    }
    else
    {
        DestroyAllSurvivorGlows();
    }

    // 2.6 Monitor far-from-survivors auto-warp & hints for mutinied SI (Ghost & materialized non-Tank SI)
    float farDist = g_cvFarWarpDist.FloatValue;
    if (farDist > 0.0)
    {
        float autoDelay = g_cvFarWarpAutoDelay.FloatValue;
        for (int i = 1; i <= MaxClients; i++)
        {
            if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i] || g_bReturning[i])
            {
                continue;
            }
            if (GetClientTeam(i) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(i))
            {
                g_fFarFromSurvSince[i] = 0.0;
                continue;
            }
            int zc = GetEntProp(i, Prop_Send, "m_zombieClass");
            if (zc == MUTINY_ZC_TANK)
            {
                g_fFarFromSurvSince[i] = 0.0;
                continue;
            }

            int nearestSurv = 0;
            float dist = GetNearestAliveSurvivorDistance(i, nearestSurv);
            bool isGhost = (GetEntProp(i, Prop_Send, "m_isGhost") == 1);

            if (dist < farDist || (!isGhost && (IsInfectedPinningAnyone(i) || now < g_fNextFarWarpTime[i])))
            {
                g_fFarFromSurvSince[i] = 0.0;
                continue;
            }

            if (!isGhost)
            {
                float curPos[3];
                GetClientAbsOrigin(i, curPos);
                if (IsPositionVisibleToAnySurvivor(curPos, 0.0))
                {
                    g_fFarFromSurvSince[i] = 0.0;
                    continue;
                }
            }

            if (g_fFarFromSurvSince[i] <= 0.0)
            {
                g_fFarFromSurvSince[i] = now;
            }

            if (autoDelay > 0.0)
            {
                float remain = autoDelay - (now - g_fFarFromSurvSince[i]);
                if (remain <= 0.0)
                {
                    if (!WarpInfectedNearSurvivors(i, true))
                    {
                        // Retry in 2s if no hidden spot found this tick
                        g_fFarFromSurvSince[i] = now - autoDelay + 2.0;
                    }
                }
                else if (now >= g_fNextFarWarpHint[i])
                {
                    g_fNextFarWarpHint[i] = now + 1.0;
                    Mutiny_PrintHintText(i, "%t", "Core_FarWarpCountdownHint", RoundToCeil(remain));
                }
            }
            else if (now >= g_fNextFarWarpHint[i])
            {
                g_fNextFarWarpHint[i] = now + 3.0;
                Mutiny_PrintHintText(i, "%t", "Core_FarWarpPromptHint");
            }
        }
    }

    // 3. Draw nearby func_simpleladder climb tracks for mutinied human Infected players
    if (g_cvLadderGuide.BoolValue && g_iBeamSprite != -1 && now >= g_fNextLadderDrawTime)
    {
        g_fNextLadderDrawTime = now + 0.90;
        if (g_iCachedLadderCount == 0)
        {
            CacheMapLadders();
        }
        if (g_iCachedLadderCount > 0)
        {
            for (int i = 1; i <= MaxClients; i++)
            {
                if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i] || g_bReturning[i])
                {
                    continue;
                }
                if (GetClientTeam(i) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(i))
                {
                    continue;
                }
                DrawNearbyLaddersForClient(i);
            }
        }
    }

    // 4. Hosted Survivor Bot Smart AI & Smart Healing
    if (g_cvBotSmartEnable.BoolValue || g_cvBotSmartHeal.BoolValue)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i])
            {
                continue;
            }
            int bot = GetClientOfUserId(g_iOwnedBotUserId[i]);
            if (!Mutiny_IsValidClient(bot) || !IsFakeClient(bot) || GetClientTeam(bot) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(bot))
            {
                continue;
            }
            ProcessHostedBotAI(bot, now);
        }
    }

    return Plugin_Continue;
}

void ProcessHostedBotAI(int bot, float now)
{
    if (L4D_IsPlayerIncapacitated(bot) || IsPlayerPinnedOrHanging(bot))
    {
        return;
    }
    // Avoid interrupting active revive / healing animation
    if (GetEntPropEnt(bot, Prop_Send, "m_reviveTarget") > 0 || GetEntProp(bot, Prop_Send, "m_iCurrentUseAction") != 0)
    {
        return;
    }

    // A. Smart Healing (Medkit teammate priority -> Red HP pills/adrenaline -> Temp HP medkit)
    if (g_cvBotSmartHeal.BoolValue && now >= g_fBotNextHealCheck[bot])
    {
        int medkit = GetPlayerWeaponSlot(bot, 3);
        int pills  = GetPlayerWeaponSlot(bot, 4);
        bool hasMedkit = IsValidWeaponClass(medkit, "weapon_first_aid_kit");
        bool hasPills  = (IsValidWeaponClass(pills, "weapon_pain_pills") || IsValidWeaponClass(pills, "weapon_adrenaline"));

        // Priority 1: Heal a qualifying teammate with medkit
        if (hasMedkit)
        {
            int needyMate = FindNeedyTeammateForMedkit(bot, g_cvBotHealTeammateRange.FloatValue);
            if (needyMate > 0)
            {
                AimBotAtTarget(bot, needyMate);
                EquipWeaponEntity(bot, medkit);
                g_iBotForceAttackFrames[bot] = 12; // Hold secondary/use heal assist briefly
                g_fBotNextHealCheck[bot] = now + 5.0;
                return;
            }
        }

        int realHp = GetClientHealth(bot);
        int tempHp = L4D_GetPlayerTempHealth(bot);
        bool isBW  = (GetEntProp(bot, Prop_Send, "m_bIsOnThirdStrike") == 1);

        // Priority 2: Red health -> prefer Pills / Adrenaline
        if (hasPills && !isBW && realHp <= g_cvBotPillsRedHp.IntValue && (realHp + tempHp) <= 65)
        {
            EquipWeaponEntity(bot, pills);
            g_iBotForceAttackFrames[bot] = 4;
            g_fBotNextHealCheck[bot] = now + 4.0;
            return;
        }

        // Priority 3: Temp-health reliant or Black-and-White -> prefer Medkit
        if (hasMedkit && (isBW || (realHp <= g_cvBotMedkitRealHp.IntValue && tempHp >= 10) || (realHp + tempHp) <= g_cvBotMedkitRealHp.IntValue))
        {
            EquipWeaponEntity(bot, medkit);
            g_iBotForceAttackFrames[bot] = 6;
            g_fBotNextHealCheck[bot] = now + 5.0;
            return;
        }
    }

    // B. Smart Anti-Pin Support (aim at nearby SI pinning a teammate)
    if (g_cvBotSmartEnable.BoolValue)
    {
        int threat = FindNearbyPinningThreat(bot, 450.0);
        if (threat > 0)
        {
            AimBotAtTarget(bot, threat);
        }
    }
}

public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon)
{
    int prevButtons = g_iLastButtons[client];
    g_iLastButtons[client] = buttons;

    // Ghost & materialized SI controls:
    // - Ghost: Left-Click = materialize, E = warp to hidden spot near survivors, R = cycle SI class
    // - Materialized SI: E = warp near survivors when too far & out of sight
    // IMPORTANT: Never call L4D_SetClass / L4D_MaterializeFromGhost / TeleportEntity directly inside OnPlayerRunCmd!
    if (g_bRoundActive && !IsFakeClient(client) && g_bIsMutinied[client] && !g_bReturning[client] && GetClientTeam(client) == MUTINY_TEAM_INFECTED && IsPlayerAlive(client))
    {
        float now = GetGameTime();
        if (GetEntProp(client, Prop_Send, "m_isGhost") == 1)
        {
            bool changed = false;

            if ((buttons & IN_ATTACK) && !(prevButtons & IN_ATTACK) && now >= g_fNextGhostAttack[client])
            {
                g_fNextGhostAttack[client] = now + 0.5;
                buttons &= ~IN_ATTACK;
                changed = true;
                RequestFrame(Frame_GhostTryMaterialize, GetClientUserId(client));
            }
            if ((buttons & IN_USE) && now >= g_fNextGhostWarp[client])
            {
                g_fNextGhostWarp[client] = now + 1.5;
                RequestFrame(Frame_GhostWarpToSafeSpot, GetClientUserId(client));
            }
            if ((buttons & IN_RELOAD) && now >= g_fNextGhostClassSwitch[client])
            {
                g_fNextGhostClassSwitch[client] = now + 0.5;
                RequestFrame(Frame_GhostCycleClass, GetClientUserId(client));
            }
            if (changed)
            {
                return Plugin_Changed;
            }
        }
        else if ((buttons & IN_USE) && !(prevButtons & IN_USE) && now >= g_fNextFarWarpTime[client])
        {
            RequestFrame(Frame_AliveSITryFarWarp, GetClientUserId(client));
        }
    }

    if (g_iBotForceAttackFrames[client] > 0 && IsFakeClient(client) && IsPlayerAlive(client))
    {
        if (GetEntProp(client, Prop_Send, "m_iCurrentUseAction") != 0)
        {
            g_iBotForceAttackFrames[client] = 0;
            return Plugin_Continue;
        }
        g_iBotForceAttackFrames[client]--;
        int activeWep = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon");
        if (IsValidWeaponClass(activeWep, "weapon_pain_pills") || IsValidWeaponClass(activeWep, "weapon_adrenaline"))
        {
            buttons |= IN_ATTACK;
            return Plugin_Changed;
        }
        if (IsValidWeaponClass(activeWep, "weapon_first_aid_kit"))
        {
            // Secondary attack heals teammate in front; primary attack heals self
            int needyMate = FindNeedyTeammateForMedkit(client, 130.0);
            if (needyMate > 0)
            {
                ComputeAimAngles(client, needyMate, angles);
                buttons |= IN_ATTACK2;
            }
            else
            {
                buttons |= IN_ATTACK;
            }
            return Plugin_Changed;
        }
    }
    return Plugin_Continue;
}


// ============================================================================
// Core Submodules
// ============================================================================
#include "l4d2_mutiny_core/menus_admin.inc"
#include "l4d2_mutiny_core/vote_adminmenu.inc"
#include "l4d2_mutiny_core/update_check.inc"
#include "l4d2_mutiny_core/spawn_warp.inc"
#include "l4d2_mutiny_core/state_return.inc"
#include "l4d2_mutiny_core/visuals_glow.inc"
#include "l4d2_mutiny_core/helpers_natives.inc"
