#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <clientprefs>
#include <left4dhooks>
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

// Optional left4dhooks nav/unstuck native availability (supports older left4dhooks versions)
bool            g_bHasNativeNearestNav = false;
bool            g_bHasNativeBuildPath = false;
bool            g_bHasNativeWarpStuck = false;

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

    RegPluginLibrary("l4d2_mutiny_core");
    return APLRes_Success;
}

public void OnAllPluginsLoaded()
{
    g_bHasNativeNearestNav = (GetFeatureStatus(FeatureType_Native, "L4D_GetNearestNavArea") == FeatureStatus_Available);
    g_bHasNativeBuildPath  = (GetFeatureStatus(FeatureType_Native, "L4D2_NavAreaBuildPath") == FeatureStatus_Available);
    g_bHasNativeWarpStuck  = (GetFeatureStatus(FeatureType_Native, "L4D_WarpToValidPositionIfStuck") == FeatureStatus_Available);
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
    g_iBeamSprite = PrecacheModel(LADDER_BEAM_SPRITE, true);
    g_iCachedLadderCount = 0;
    g_fNextLadderDrawTime = 0.0;
    CreateTimer(1.5, Timer_CacheMapLadders, _, TIMER_FLAG_NO_MAPCHANGE);
    CreateTimer(1.5, Timer_CheckStrandedPlayers, _, TIMER_FLAG_NO_MAPCHANGE);
    CreateTimer(4.0, Timer_CheckStrandedPlayers, _, TIMER_FLAG_NO_MAPCHANGE);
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
    PrintToChat(client, "%T 当前个人意愿：普通特感 %s | 坦克 %s（输入 \x04!mpref\x01 可随时修改）。",
        "Tag", client,
        g_bOptIn[client] ? "\x04[开启]\x01" : "\x03[关闭]\x01",
        g_bOptInTank[client] ? "\x04[开启]\x01" : "\x03[关闭]\x01");

    if (g_cvJoinHint.BoolValue)
    {
        PrintToChat(client, "%T 输入 \x04!mmenu\x01 打开功能菜单，\x04!mhelp\x01 查看玩法说明。", "Tag", client);
    }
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
    PrintToChat(client, "%T \x04=== 反水娱乐玩法说明 ===\x01", "Tag", client);
    PrintToChat(client, " * 输入 \x04!mmenu\x01 打开功能菜单（变特感、管坦克、甩锅、查战绩等）。");
    PrintToChat(client, " * 输入 \x04!mpref\x01 设置个人意愿（分别开关普通特感与坦克）。");
    PrintToChat(client, " * 灵魂状态：\x04左键\x01 复活 | \x04E\x01 传送至附近 | \x04R\x01 换特感 | \x04!mcancel / !mback\x01 提前回归。");
    PrintToChat(client, " * 完整指令列表已输出至控制台（按 \x04~\x01 查看）。");
    return Plugin_Handled;
}

void PrintHelpToConsole(int client)
{
    int humans = GetEffectiveHumanCount();
    int active = GetOccupiedSlotCount();
    int maxSlots = GetMaxActiveSlots();

    PrintLineToConsoleOrServer(client, "============================================================");
    PrintLineToConsoleOrServer(client, " Left4Mutiny 反水娱乐 - 玩法与指令说明");
    PrintLineToConsoleOrServer(client, " 当前状态: %s | 在线玩家: %d | 特感名额: %d/%d",
        g_cvEnable.BoolValue ? "已开启" : "已关闭", humans, active, maxSlots);
    PrintLineToConsoleOrServer(client, "------------------------------------------------------------");
    PrintLineToConsoleOrServer(client, " 推荐输入 !mmenu 直接使用菜单操作大部分功能");
    PrintLineToConsoleOrServer(client, " [玩家指令]");
    PrintLineToConsoleOrServer(client, "  !mmenu               : 打开功能菜单");
    PrintLineToConsoleOrServer(client, "  !mpref / !mutinyopt  : 设置个人意愿（分别开关普通特感与坦克）");
    PrintLineToConsoleOrServer(client, "  !mutiny / !mturn     : 存活时主动申请反水变身特感");
    PrintLineToConsoleOrServer(client, "  !mcancel             : 取消反水倒计时，或提前返回幸存者阵营");
    PrintLineToConsoleOrServer(client, "  !mback               : 提前结束反水，返回幸存者阵营");
    PrintLineToConsoleOrServer(client, "  !mtank               : 控制坦克时打开转交菜单");
    PrintLineToConsoleOrServer(client, "  !mpasstank           : 打开坦克转交菜单（指定玩家 / 随机玩家 / 交给 AI）");
    PrintLineToConsoleOrServer(client, "  !mrevenge            : 阵亡后申请客串特感");
    PrintLineToConsoleOrServer(client, "  !mffstats / !mffrank : 查看黑枪战绩排行");
    PrintLineToConsoleOrServer(client, "  !mblame [玩家名]     : 查看甩锅榜单，或向指定队友甩锅");
    PrintLineToConsoleOrServer(client, "  !mstats              : 查看本局反水战绩");
    PrintLineToConsoleOrServer(client, "  !mhelp               : 查看本帮助说明");
    PrintLineToConsoleOrServer(client, "------------------------------------------------------------");
    PrintLineToConsoleOrServer(client, " [基本规则]");
    PrintLineToConsoleOrServer(client, "  1. 数值倍率: 普通特感 %.0f%% 血量 / %.0f%% 伤害，坦克 %.0f%% 血量 / %.0f%% 伤害",
        g_cvSIHpMult.FloatValue * 100.0, g_cvSIDmgMult.FloatValue * 100.0,
        g_cvTankHpMult.FloatValue * 100.0, g_cvTankDmgMult.FloatValue * 100.0);
    PrintLineToConsoleOrServer(client, "  2. 生命次数: 单次反水最多阵亡 %d 次后回归（阵亡客串在被救活前不限次数）", g_cvMaxSpawns.IntValue);
    PrintLineToConsoleOrServer(client, "  3. 坦克接管: 满 %d 人时随机分配给生还者，可随时输入 !mpasstank 转交队友或交给 AI", g_cvTankMinPlayers.IntValue);
    PrintLineToConsoleOrServer(client, "  4. 过关保护: 全员进入终点安全屋时自动召回所有特感");

    bool isAdmin = (client == 0 || CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG));
    if (isAdmin)
    {
        PrintLineToConsoleOrServer(client, "------------------------------------------------------------");
        PrintLineToConsoleOrServer(client, " [管理员指令] (均可在 !mmenu 菜单中直接操作)");
        PrintLineToConsoleOrServer(client, "  !mforceturn / !mutiny_force_turn <玩家> [特感] : 强制将玩家变为指定特感或坦克");
        PrintLineToConsoleOrServer(client, "  !mforceback / !mutiny_force_back [玩家]        : 强制召回指定或全部反水玩家");
        PrintLineToConsoleOrServer(client, "  !mtoggle    / !mutiny_toggle [0|1]             : 开启或关闭反水娱乐插件");
        PrintLineToConsoleOrServer(client, "  !mreload    / !mutiny_reload                   : 重载反水娱乐插件与配置");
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
    menu.SetTitle("个人意愿设置（自动保存）\n点击切换开关：");

    char item[96];
    FormatEx(item, sizeof(item), "普通特感参与意愿: [%s]", g_bOptIn[client] ? "开启" : "关闭");
    menu.AddItem("si", item);

    FormatEx(item, sizeof(item), "坦克接管意愿: [%s]", g_bOptInTank[client] ? "开启" : "关闭");
    menu.AddItem("tank", item);

    menu.AddItem("back_mmenu", "返回功能菜单");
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
            PrintToChat(client, "%T 普通特感参与意愿已设为：%s。", "Tag", client, g_bOptIn[client] ? "\x04开启\x01" : "\x03关闭\x01");
            RequestFrame(Frame_OpenPrefMenu, GetClientUserId(client));
        }
        else if (StrEqual(info, "tank"))
        {
            g_bOptInTank[client] = !g_bOptInTank[client];
            SaveClientOptInPreferences(client);
            PrintToChat(client, "%T 坦克接管意愿已设为：%s。", "Tag", client, g_bOptInTank[client] ? "\x04开启\x01" : "\x03关闭\x01");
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
        && !CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG)
        && !CheckCommandAccess(client, "sm_mutiny_reload", ADMFLAG_CONFIG)
        && !CheckCommandAccess(client, "sm_mutiny_force_turn", ADMFLAG_SLAY)
        && !CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
    {
        char deny[128];
        GetModeDisabledReason(deny, sizeof(deny));
        PrintToChat(client, "%T %s", "Tag", client, deny);
        return Plugin_Handled;
    }
    ShowMutinyMainMenu(client);
    return Plugin_Handled;
}

void ShowMutinyMainMenu(int client)
{
    Menu menu = new Menu(MenuHandler_MutinyMain);
    menu.SetTitle("反水娱乐菜单");

    bool isMutinied = g_bIsMutinied[client];
    bool isTank = (isMutinied && GetClientTeam(client) == MUTINY_TEAM_INFECTED && IsPlayerAlive(client)
        && GetEntProp(client, Prop_Send, "m_zombieClass") == MUTINY_ZC_TANK);

    if (isTank)
    {
        menu.AddItem("mpasstank", "[坦克] 转交队友 / 交给 AI (!mpasstank)");
        menu.AddItem("back",      "[回归] 提前返回幸存者 (!mcancel)");
    }
    else if (isMutinied)
    {
        menu.AddItem("back",     "[回归] 提前返回幸存者 (!mcancel)");
    }
    else if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        if (IsPlayerAlive(client))
        {
            menu.AddItem("mutiny", "[反水] 主动变身特感 (!mutiny)");
            menu.AddItem("cancel", "[取消] 取消反水倒计时 (!mcancel)");
        }
        else
        {
            menu.AddItem("revenge", "[客串] 阵亡客串特感 (!mrevenge)");
        }
    }

    char prefLabel[96];
    FormatEx(prefLabel, sizeof(prefLabel), "[意愿] 个人设置：特感[%s] / 坦克[%s]",
        g_bOptIn[client] ? "开" : "关", g_bOptInTank[client] ? "开" : "关");
    menu.AddItem("pref", prefLabel);

    menu.AddItem("blame_target", "[甩锅] 选择队友甩锅 (!mblame)");
    menu.AddItem("mstats",       "[战绩] 查看反水战绩 (!mstats)");
    menu.AddItem("mffstats",     "[黑枪] 查看黑枪排行 (!mffstats)");
    menu.AddItem("blame",        "[甩锅] 查看甩锅榜单 (!mblame)");
    menu.AddItem("mhelp",        "[帮助] 查看玩法说明 (!mhelp)");

    if (CheckCommandAccess(client, "sm_mutiny_force_turn", ADMFLAG_SLAY))
    {
        menu.AddItem("admin_force_turn", "[管理] 指定玩家变身特感/坦克");
    }
    if (CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
    {
        menu.AddItem("admin_recall_one", "[管理] 召回指定反水玩家");
        menu.AddItem("admin_recall_all", "[管理] 召回全部反水玩家");
    }
    if (CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG))
    {
        char toggleLabel[96];
        FormatEx(toggleLabel, sizeof(toggleLabel), "[管理] 插件开关：[%s]",
            g_cvEnable.BoolValue ? "已开启" : "已关闭");
        menu.AddItem("admin_toggle", toggleLabel);
    }
    if (CheckCommandAccess(client, "sm_mutiny_reload", ADMFLAG_CONFIG))
    {
        menu.AddItem("admin_reload", "[管理] 重载插件与配置");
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
                PrintToChat(client, "%T 你当前并未处于反水状态。", "Tag", client);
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
                PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
                PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
            }
        }
        else if (StrEqual(info, "admin_recall_all"))
        {
            if (CheckCommandAccess(client, "sm_mutiny_force_back", ADMFLAG_SLAY))
            {
                int count = GetActiveMutinyCount();
                if (count <= 0)
                {
                    PrintToChat(client, "%T 当前没有处于反水状态的玩家。", "Tag", client);
                }
                else
                {
                    RecallAllMutinied(MutinyReturn_AdminForce, false);
                    PrintToChatAll("%T 管理员 \x05%N\x01 已将所有反水玩家召回幸存者阵营。", "Tag", LANG_SERVER, client);
                }
            }
            else
            {
                PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
                PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
                PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
        PrintToChat(admin, "%T 该玩家已离线。", "Tag", admin);
        return;
    }
    ShowAdminPickClassMenu(admin, target);
}

void ShowBlameTargetMenu(int client)
{
    Menu menu = new Menu(MenuHandler_BlameTarget);
    menu.SetTitle("[甩锅] 选择要扣黑锅的玩家：");

    int added = 0;
    char uidStr[16], label[80];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;
        IntToString(GetClientUserId(i), uidStr, sizeof(uidStr));
        FormatEx(label, sizeof(label), "%N%s", i, (i == client) ? " [自己]" : "");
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
    menu.SetTitle("[管理] 选择要强制恢复为幸存者的反水玩家：");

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
        PrintToChat(admin, "%T 当前没有处于反水状态的玩家。", "Tag", admin);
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
            PrintToChat(admin, "%T 你没有管理员权限执行此操作。", "Tag", admin);
            return 0;
        }
        char uidStr[16];
        menu.GetItem(item, uidStr, sizeof(uidStr));
        int target = GetClientOfUserId(StringToInt(uidStr));
        if (Mutiny_IsValidHuman(target) && g_bIsMutinied[target])
        {
            ReturnClientToSurvivor(target, MutinyReturn_AdminForce);
            PrintToChatAll("%T 管理员 \x05%N\x01 已强制将 \x05%N\x01 恢复为幸存者。", "Tag", LANG_SERVER, admin, target);
        }
    }
    return 0;
}

void ShowAdminPickPlayerMenu(int admin)
{
    Menu menu = new Menu(MenuHandler_AdminPickPlayer);
    menu.SetTitle("选择要变身特感/坦克的玩家");

    int added = 0;
    char uidStr[16], label[96];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i)) continue;
        int team = GetClientTeam(i);
        if (team != MUTINY_TEAM_SURVIVOR && team != MUTINY_TEAM_INFECTED) continue;

        IntToString(GetClientUserId(i), uidStr, sizeof(uidStr));
        char stateTag[16];
        if (team == MUTINY_TEAM_INFECTED)
        {
            strcopy(stateTag, sizeof(stateTag), "特感中");
        }
        else if (IsPlayerAlive(i))
        {
            strcopy(stateTag, sizeof(stateTag), "存活");
        }
        else
        {
            strcopy(stateTag, sizeof(stateTag), "已阵亡");
        }
        FormatEx(label, sizeof(label), "%N%s (%s)", i, (i == admin) ? " [自己]" : "", stateTag);
        menu.AddItem(uidStr, label);
        added++;
    }

    if (added == 0)
    {
        delete menu;
        PrintToChat(admin, "%T 当前没有可选择的真人玩家。", "Tag", admin);
        return;
    }

    menu.AddItem("back_main", "返回主菜单");
    menu.ExitButton = true;
    if (!menu.Display(admin, 30))
    {
        PrintToChat(admin, "%T 菜单未能弹出，可直接使用 \x04!mforceturn <玩家> [特感]\x01。", "Tag", admin);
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
            PrintToChat(admin, "%T 你没有管理员权限执行此操作。", "Tag", admin);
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
            PrintToChat(admin, "%T 该玩家已离线。", "Tag", admin);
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
    menu.SetTitle("选择要将 %N 变成的特感", target);

    char info[24];
    FormatEx(info, sizeof(info), "%d:8", targetUid); menu.AddItem(info, "Tank (坦克)");
    FormatEx(info, sizeof(info), "%d:3", targetUid); menu.AddItem(info, "Hunter (飞扑)");
    FormatEx(info, sizeof(info), "%d:6", targetUid); menu.AddItem(info, "Charger (牛牛)");
    FormatEx(info, sizeof(info), "%d:5", targetUid); menu.AddItem(info, "Jockey (猴子)");
    FormatEx(info, sizeof(info), "%d:1", targetUid); menu.AddItem(info, "Smoker (长舌)");
    FormatEx(info, sizeof(info), "%d:2", targetUid); menu.AddItem(info, "Boomer (胖子)");
    FormatEx(info, sizeof(info), "%d:4", targetUid); menu.AddItem(info, "Spitter (口水)");
    FormatEx(info, sizeof(info), "%d:0", targetUid); menu.AddItem(info, "随机普通特感");
    menu.ExitButton = true;
    if (!menu.Display(admin, 30))
    {
        PrintToChat(admin, "%T 菜单未能弹出，可直接使用 \x04!mforceturn <玩家> [特感]\x01。", "Tag", admin);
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
            PrintToChat(admin, "%T 你没有管理员权限执行此操作。", "Tag", admin);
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
            PrintToChat(admin, "%T 目标玩家已离线。", "Tag", admin);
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
        if (admin > 0) PrintToChat(admin, "%T 当前回合尚未就绪，请稍后再试。", "Tag", admin);
        else ReplyToCommand(admin, "[反水娱乐] 当前回合尚未就绪，请稍后再试。");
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
                PrintToChatAll("%T 管理员 \x05%N\x01 将 \x05%N\x01 的特感强制切换为了 \x03%s\x01！", "Tag", LANG_SERVER, admin, target, zName);
            }
            else
            {
                PrintToChatAll("%T 控制台将 \x05%N\x01 的特感强制切换为了 \x03%s\x01！", "Tag", LANG_SERVER, target, zName);
            }
            return;
        }
        if (admin > 0)
        {
            PrintToChat(admin, "%T %N 当前已经在反水状态中，请先将其恢复为幸存者再强制变坦克。", "Tag", admin, target);
        }
        return;
    }

    if (GetClientTeam(target) != MUTINY_TEAM_SURVIVOR)
    {
        if (admin > 0) PrintToChat(admin, "%T 只能对幸存者阵营的玩家执行强制变身。", "Tag", admin);
        else ReplyToCommand(admin, "[反水娱乐] 只能对幸存者阵营的玩家执行强制变身。");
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
            if (admin > 0) PrintToChat(admin, "%T 坦克生成失败，请换个位置重试。", "Tag", admin);
            else ReplyToCommand(admin, "[反水娱乐] 坦克生成失败，请换个位置重试。");
            return;
        }

        StartMutinyBypassChecks(target, MutinyReason_TankTakeOver, MutinySpawn_TakeOverBot, MUTINY_ZC_TANK, 0.0, tankBot, 1);
        if (admin > 0)
        {
            PrintToChatAll("%T 管理员 \x05%N\x01 已将 \x05%N\x01 变成了 \x03Tank\x01！", "Tag", LANG_SERVER, admin, target);
        }
        else
        {
            PrintToChatAll("%T 控制台已将 \x05%N\x01 变成了 \x03Tank\x01！", "Tag", LANG_SERVER, target);
        }
        return;
    }

    StartMutinyBypassChecks(target, MutinyReason_Custom, MutinySpawn_Ghost, zc, g_cvDefaultDuration.FloatValue, 0, g_cvMaxSpawns.IntValue);
    if (admin > 0)
    {
        PrintToChatAll("%T 管理员 \x05%N\x01 强制将 \x05%N\x01 变成了 \x03%s\x01！", "Tag", LANG_SERVER, admin, target, zName);
    }
    else
    {
        PrintToChatAll("%T 控制台强制将 \x05%N\x01 变成了 \x03%s\x01！", "Tag", LANG_SERVER, target, zName);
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
            PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
            ReplyToCommand(client, "[Left4Mutiny] 用法: sm_mutiny_force_turn <玩家> [tank/hunter/charger/jockey/smoker/boomer/spitter]");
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
        PrintToChat(client, "%T 你当前并未处于反水状态。", "Tag", client);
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
            PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
            PrintToChat(client, "%T 已召回所有反水玩家。", "Tag", client);
        }
        else
        {
            ReplyToCommand(client, "[Left4Mutiny] 已召回所有反水玩家。");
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
            PrintToChat(client, "%T \x05%N\x01 当前不在反水状态。", "Tag", client, target);
        }
        else
        {
            ReplyToCommand(client, "[Left4Mutiny] %N 当前不在反水状态。", target);
        }
        return;
    }
    ReturnClientToSurvivor(target, MutinyReturn_AdminForce);
    if (client > 0)
    {
        PrintToChat(client, "%T 已强制将 \x05%N\x01 召回幸存者阵营。", "Tag", client, target);
    }
    else
    {
        ReplyToCommand(client, "[Left4Mutiny] 已强制将 %N 召回幸存者阵营。", target);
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
        PrintToChatAll("%T 管理员已关闭反水娱乐插件，所有反水玩家已安全归位。", "Tag", LANG_SERVER);
    }
    else
    {
        PrintToChatAll("%T 反水娱乐插件已重新开启！", "Tag", LANG_SERVER);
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
            PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
        PrintToChat(client, "%T 插件已%s。", "Tag", client, targetState ? "开启" : "关闭");
    }
    else
    {
        ReplyToCommand(client, "[反水娱乐] 插件已%s。", targetState ? "开启" : "关闭");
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
            PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
            PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
            PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
            PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
            return isSilent ? Plugin_Handled : Plugin_Continue;
        }
        bool targetState = !g_cvEnable.BoolValue;
        if (count >= 2 && tokens[1][0] != '\0')
        {
            targetState = (StringToInt(tokens[1]) != 0);
        }
        g_cvEnable.BoolValue = targetState;
        PrintToChat(client, "%T 插件已%s。", "Tag", client, targetState ? "开启" : "关闭");
        return isSilent ? Plugin_Handled : Plugin_Continue;
    }
    else if (StrEqual(tokens[0], "mreload", false) || StrEqual(tokens[0], "mutiny_reload", false))
    {
        g_fLastAdminCmdTime[client] = GetGameTime();
        if (!CheckCommandAccess(client, "sm_mutiny_reload", ADMFLAG_CONFIG))
        {
            PrintToChat(client, "%T 你没有管理员权限执行此操作。", "Tag", client);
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
        PrintToChat(client, "%T 正在召回反水玩家并重载插件...", "Tag", client);
    }
    else
    {
        ReplyToCommand(client, "[反水娱乐] 正在召回反水玩家并重载插件...");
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
        PrintCenterText(client, "特感重生倒计时: %d 秒 (已阵亡 %d 次)", secsLeft, g_iDeathCount[client]);
        PrintHintText(client, "尚未被队友救活，%d 秒后可继续扮演特感", secsLeft);
    }
    else
    {
        int left = g_iMaxSpawns[client] - g_iDeathCount[client];
        PrintCenterText(client, "特感重生倒计时: %d 秒 (剩余 %d 次)", secsLeft, left);
        PrintHintText(client, "特感阵亡 (%d/%d)，%d 秒后重生...", g_iDeathCount[client], g_iMaxSpawns[client], secsLeft);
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
    PrintHintText(client, "当前特感 [%s]：左键复活 | E 传送至附近 | R 换特感 | !mcancel 回归", zName);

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
            PrintHintText(client, "Tank 出生位置受阻，已自动传送至附近开阔位置！");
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
int CheckGhostSpawnVisibility(int client, char[] reason, int maxlen)
{
    float ghostOrigin[3];
    GetClientAbsOrigin(client, ghostOrigin);

    bool ducking = ((GetEntityFlags(client) & FL_DUCKING) != 0);
    float ghostCenter[3];
    ghostCenter[0] = ghostOrigin[0];
    ghostCenter[1] = ghostOrigin[1];
    ghostCenter[2] = ghostOrigin[2] + (ducking ? 26.0 : 36.0);

    float samplePts[3][3];
    samplePts[0][0] = ghostOrigin[0];
    samplePts[0][1] = ghostOrigin[1];
    samplePts[0][2] = ghostOrigin[2] + 16.0;

    samplePts[1][0] = ghostOrigin[0];
    samplePts[1][1] = ghostOrigin[1];
    samplePts[1][2] = ghostOrigin[2] + (ducking ? 28.0 : 38.0);

    samplePts[2][0] = ghostOrigin[0];
    samplePts[2][1] = ghostOrigin[1];
    samplePts[2][2] = ghostOrigin[2] + (ducking ? 44.0 : 60.0);

    float minDist = g_cvGhostMinDist.FloatValue;
    float survEye[3], survAng[3], survFwd[3], toGhost[3];

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }

        GetClientEyePosition(i, survEye);
        float dist = GetVectorDistance(survEye, ghostCenter);

        if (minDist > 0.0 && dist < minDist)
        {
            FormatEx(reason, maxlen, "距离幸存者过近，无法在此复活！请远离或按 E 传送至安全点");
            return 1;
        }

        // Check if ghost is within survivor's field of view
        GetClientEyeAngles(i, survAng);
        GetAngleVectors(survAng, survFwd, NULL_VECTOR, NULL_VECTOR);
        MakeVectorFromPoints(survEye, ghostCenter, toGhost);
        NormalizeVector(toGhost, toGhost);

        float dot = GetVectorDotProduct(survFwd, toGhost);
        // Cover 16:9 widescreen FOV (~60 deg half-angle at distance, ~70 deg up close)
        float cosThreshold = (dist < 350.0) ? 0.35 : 0.50;
        if (dot <= cosThreshold)
        {
            continue;
        }

        // Ray-trace from survivor's eye to ghost's lower/mid/upper body (ignoring players)
        for (int p = 0; p < 3; p++)
        {
            Handle tr = TR_TraceRayFilterEx(survEye, samplePts[p], MASK_VISIBLE, RayType_EndPoint, TraceFilter_IgnorePlayers, client);
            bool blocked = (TR_DidHit(tr) && TR_GetFraction(tr) < 0.98);
            delete tr;

            if (!blocked)
            {
                FormatEx(reason, maxlen, "正处于幸存者视线内！请躲到掩体后或视野盲区，或按 E 传送至隐藏点再复活");
                return 2;
            }
        }
    }

    return 0;
}

bool IsPositionVisibleToAnySurvivor(const float pos[3], float minDist)
{
    float center[3];
    center[0] = pos[0];
    center[1] = pos[1];
    center[2] = pos[2] + 38.0;

    float head[3];
    head[0] = pos[0];
    head[1] = pos[1];
    head[2] = pos[2] + 60.0;

    float survEye[3], survAng[3], survFwd[3], toPos[3];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        GetClientEyePosition(i, survEye);
        float dist = GetVectorDistance(survEye, center);
        if (minDist > 0.0 && dist < minDist)
        {
            return true;
        }

        GetClientEyeAngles(i, survAng);
        GetAngleVectors(survAng, survFwd, NULL_VECTOR, NULL_VECTOR);
        MakeVectorFromPoints(survEye, center, toPos);
        NormalizeVector(toPos, toPos);

        float dot = GetVectorDotProduct(survFwd, toPos);
        float cosThreshold = (dist < 350.0) ? 0.35 : 0.50;
        if (dot <= cosThreshold)
        {
            continue;
        }

        Handle tr = TR_TraceRayFilterEx(survEye, center, MASK_VISIBLE, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
        bool blockedCenter = (TR_DidHit(tr) && TR_GetFraction(tr) < 0.98);
        delete tr;
        if (!blockedCenter)
        {
            return true;
        }

        tr = TR_TraceRayFilterEx(survEye, head, MASK_VISIBLE, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
        bool blockedHead = (TR_DidHit(tr) && TR_GetFraction(tr) < 0.98);
        delete tr;
        if (!blockedHead)
        {
            return true;
        }
    }
    return false;
}

void GetInfectedHullBounds(int zc, float mins[3], float maxs[3])
{
    if (zc == MUTINY_ZC_TANK)
    {
        mins[0] = -20.0; mins[1] = -20.0; mins[2] = 0.0;
        maxs[0] =  20.0; maxs[1] =  20.0; maxs[2] = 82.0;
    }
    else
    {
        mins[0] = -16.0; mins[1] = -16.0; mins[2] = 0.0;
        maxs[0] =  16.0; maxs[1] =  16.0; maxs[2] = 72.0;
    }
}

/**
 * Check if a live/ghost infected player is stuck inside solid geometry, outside the world,
 * off-NavMesh, or has no walkable NavMesh path to any alive survivor.
 */
bool IsClientStuckOrUnreachable(int client, float maxPathLen = 2800.0)
{
    if (!Mutiny_IsValidClient(client) || !IsPlayerAlive(client))
    {
        return false;
    }

    float pos[3];
    GetClientAbsOrigin(client, pos);
    if (TR_PointOutsideWorld(pos))
    {
        return true;
    }

    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    float mins[3], maxs[3];
    GetInfectedHullBounds(zc, mins, maxs);

    Handle hullTr = TR_TraceHullFilterEx(pos, pos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnorePlayers, client);
    bool stuck = (TR_DidHit(hullTr) || TR_StartSolid(hullTr) || TR_AllSolid(hullTr));
    delete hullTr;
    if (stuck)
    {
        return true;
    }

    if (g_bHasNativeNearestNav)
    {
        Address myNav = L4D_GetNearestNavArea(pos, 150.0, false, false, true, MUTINY_TEAM_INFECTED);
        if (myNav == Address_Null)
        {
            return true;
        }

        if (g_bHasNativeBuildPath)
        {
            int nearestSurv = 0;
            GetNearestAliveSurvivorDistance(client, nearestSurv);
            if (nearestSurv > 0)
            {
                float survPos[3];
                GetClientAbsOrigin(nearestSurv, survPos);
                Address survNav = L4D_GetNearestNavArea(survPos, 200.0, false, false, true, MUTINY_TEAM_SURVIVOR);
                if (survNav != Address_Null)
                {
                    if (!L4D2_NavAreaBuildPath(myNav, survNav, maxPathLen, MUTINY_TEAM_INFECTED, false))
                    {
                        return true;
                    }
                }
            }
        }
    }

    return false;
}

/**
 * Validate a candidate infected spawn position:
 * 1. Inside world bounds & standing hull completely unobstructed (never inside a wall/prop/ceiling)
 * 2. Solid floor underneath (snapped cleanly to ground)
 * 3. On a valid, unblocked NavArea with a real walkable NavMesh path to refSurvivor
 * 4. Optionally hidden from all alive survivors' line of sight and outside minDist
 */
bool IsValidInfectedSpawnSpot(const float candidatePos[3], int zc, int refSurvivor, float outPos[3], bool requireHidden)
{
    float mins[3], maxs[3];
    GetInfectedHullBounds(zc, mins, maxs);

    // Snap down to solid floor from slightly above candidatePos
    float traceStart[3], traceEnd[3];
    traceStart[0] = candidatePos[0];
    traceStart[1] = candidatePos[1];
    traceStart[2] = candidatePos[2] + 24.0;

    traceEnd[0] = candidatePos[0];
    traceEnd[1] = candidatePos[1];
    traceEnd[2] = candidatePos[2] - 72.0;

    Handle groundTr = TR_TraceRayFilterEx(traceStart, traceEnd, MASK_PLAYERSOLID, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
    bool hitGround = TR_DidHit(groundTr);
    bool startSolid = TR_StartSolid(groundTr);
    float groundPos[3];
    if (hitGround)
    {
        TR_GetEndPosition(groundPos, groundTr);
    }
    delete groundTr;

    if (!hitGround || startSolid)
    {
        return false;
    }

    // Try slight vertical clearances above groundPos (handles uneven terrain/ramps)
    bool hullClear = false;
    float checkPos[3];
    static const float zNudges[3] = {4.0, 12.0, 20.0};
    for (int n = 0; n < 3; n++)
    {
        checkPos[0] = groundPos[0];
        checkPos[1] = groundPos[1];
        checkPos[2] = groundPos[2] + zNudges[n];

        if (TR_PointOutsideWorld(checkPos))
        {
            continue;
        }

        Handle hullTr = TR_TraceHullFilterEx(checkPos, checkPos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnorePlayers, 0);
        bool blocked = (TR_DidHit(hullTr) || TR_StartSolid(hullTr) || TR_AllSolid(hullTr));
        delete hullTr;
        if (!blocked)
        {
            hullClear = true;
            break;
        }
    }

    if (!hullClear)
    {
        return false;
    }

    // Must sit on a valid Infected NavArea & have a walkable path to refSurvivor (when left4dhooks nav natives are available)
    if (g_bHasNativeNearestNav)
    {
        Address spawnNav = L4D_GetNearestNavArea(checkPos, 150.0, false, false, true, MUTINY_TEAM_INFECTED);
        if (spawnNav == Address_Null)
        {
            return false;
        }

        if (g_bHasNativeBuildPath && refSurvivor > 0 && IsClientInGame(refSurvivor) && IsPlayerAlive(refSurvivor))
        {
            float survPos[3];
            GetClientAbsOrigin(refSurvivor, survPos);
            Address survNav = L4D_GetNearestNavArea(survPos, 200.0, false, false, true, MUTINY_TEAM_SURVIVOR);
            if (survNav != Address_Null)
            {
                if (!L4D2_NavAreaBuildPath(spawnNav, survNav, 2500.0, MUTINY_TEAM_INFECTED, false))
                {
                    return false;
                }
            }
        }
    }

    if (requireHidden)
    {
        float minDist = g_cvGhostMinDist.FloatValue;
        if (minDist < 220.0) minDist = 220.0;
        if (zc == MUTINY_ZC_TANK && minDist < 320.0) minDist = 320.0;
        if (IsPositionVisibleToAnySurvivor(checkPos, minDist))
        {
            return false;
        }
    }

    outPos = checkPos;
    return true;
}

/**
 * Find a valid, hull-clear, NavMesh-reachable spawn spot near refSurvivor.
 * Tier 1: Validated Vanilla NavMesh L4D_GetRandomPZSpawnPosition (verified not in wall & reachable).
 * Tier 2: Validated Geometry + NavMesh reachable fallback for custom/third-party maps.
 * Tier 3: Optional visible-but-reachable fallback (used for Ghosts/stuck Tanks so they never stay in walls).
 */
bool FindGhostSpawnNearSurvivor(int refSurvivor, int zc, float outPos[3], bool allowVisibleFallback = false)
{
    if (refSurvivor <= 0 || !IsClientInGame(refSurvivor) || !IsPlayerAlive(refSurvivor))
    {
        refSurvivor = FindRandomAliveSurvivor();
        if (refSurvivor <= 0)
        {
            return false;
        }
    }

    // Tier 1: Try engine PZ spawn up to 8 times, strictly validating hull & NavMesh path!
    float candidate[3];
    for (int t = 0; t < 8; t++)
    {
        if (L4D_GetRandomPZSpawnPosition(refSurvivor, zc, 15, candidate))
        {
            if (IsValidInfectedSpawnSpot(candidate, zc, refSurvivor, outPos, true))
            {
                return true;
            }
        }
    }

    float survPos[3], survAng[3];
    GetClientAbsOrigin(refSurvivor, survPos);
    GetClientEyeAngles(refSurvivor, survAng);

    // Tier 2: Sample 24 candidate offsets around survivor (hidden + hull-clear + NavMesh reachable)
    float baseYaw = survAng[1] + 180.0;
    for (int attempt = 0; attempt < 24; attempt++)
    {
        float yawDeg = baseYaw + float(attempt) * 15.0 + GetRandomFloat(-7.0, 7.0);
        float yawRad = DegToRad(yawDeg);
        float radius = GetRandomFloat(280.0, 900.0);

        float traceStart[3], traceEnd[3];
        traceStart[0] = survPos[0] + Cosine(yawRad) * radius;
        traceStart[1] = survPos[1] + Sine(yawRad) * radius;
        traceStart[2] = survPos[2] + 160.0;

        traceEnd[0] = traceStart[0];
        traceEnd[1] = traceStart[1];
        traceEnd[2] = survPos[2] - 260.0;

        Handle tr = TR_TraceRayFilterEx(traceStart, traceEnd, MASK_PLAYERSOLID, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
        bool hitGround = (TR_DidHit(tr) && !TR_StartSolid(tr));
        float groundPos[3];
        if (hitGround)
        {
            TR_GetEndPosition(groundPos, tr);
        }
        delete tr;

        if (!hitGround)
        {
            continue;
        }

        if (IsValidInfectedSpawnSpot(groundPos, zc, refSurvivor, outPos, true))
        {
            return true;
        }
    }

    // Tier 3: Reachable fallback without strict LOS check (prevents spawning inside walls on cramped custom maps)
    if (allowVisibleFallback)
    {
        for (int attempt = 0; attempt < 16; attempt++)
        {
            float yawDeg = baseYaw + float(attempt) * 22.5;
            float yawRad = DegToRad(yawDeg);
            float radius = GetRandomFloat(180.0, 560.0);

            float traceStart[3], traceEnd[3];
            traceStart[0] = survPos[0] + Cosine(yawRad) * radius;
            traceStart[1] = survPos[1] + Sine(yawRad) * radius;
            traceStart[2] = survPos[2] + 120.0;

            traceEnd[0] = traceStart[0];
            traceEnd[1] = traceStart[1];
            traceEnd[2] = survPos[2] - 220.0;

            Handle tr = TR_TraceRayFilterEx(traceStart, traceEnd, MASK_PLAYERSOLID, RayType_EndPoint, TraceFilter_IgnorePlayers, 0);
            bool hitGround = (TR_DidHit(tr) && !TR_StartSolid(tr));
            float groundPos[3];
            if (hitGround)
            {
                TR_GetEndPosition(groundPos, tr);
            }
            delete tr;

            if (hitGround && IsValidInfectedSpawnSpot(groundPos, zc, refSurvivor, outPos, false))
            {
                return true;
            }
        }

        // Last-resort: refSurvivor's own position (guaranteed playable & reachable!)
        if (IsValidInfectedSpawnSpot(survPos, zc, refSurvivor, outPos, false))
        {
            return true;
        }
    }

    return false;
}

void CleanupCustomAbility(int client)
{
    int ability = GetEntPropEnt(client, Prop_Send, "m_customAbility");
    if (ability > MaxClients && IsValidEntity(ability))
    {
        RemoveEntity(ability);
        SetEntPropEnt(client, Prop_Send, "m_customAbility", -1);
    }
}

void SafeSetInfectedClass(int client, int zc)
{
    if (!Mutiny_IsValidClient(client) || GetClientTeam(client) != MUTINY_TEAM_INFECTED)
    {
        return;
    }
    if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
    {
        return;
    }
    CleanupCustomAbility(client);
    L4D_SetClass(client, zc);
}

int FindRandomAliveSurvivor()
{
    int survs[MAXPLAYERS + 1];
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(i))
        {
            survs[count++] = i;
        }
    }
    if (count <= 0)
    {
        return 0;
    }
    return survs[GetRandomInt(0, count - 1)];
}

bool IsGhostPositionClear(int client, float outPos[3])
{
    GetClientAbsOrigin(client, outPos);

    float mins[3] = {-16.0, -16.0, 0.0};
    float maxs[3] = { 16.0,  16.0, 72.0};
    if (GetEntityFlags(client) & FL_DUCKING)
    {
        maxs[2] = 52.0;
    }

    Handle tr = TR_TraceHullFilterEx(outPos, outPos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnoreSelf, client);
    bool hit = TR_DidHit(tr);
    delete tr;
    if (!hit)
    {
        return true;
    }

    // Try nudging up slightly (e.g., uneven stairs or slope)
    float tryPos[3];
    tryPos = outPos;
    tryPos[2] += 10.0;
    tr = TR_TraceHullFilterEx(tryPos, tryPos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnoreSelf, client);
    hit = TR_DidHit(tr);
    delete tr;
    if (!hit)
    {
        outPos = tryPos;
        return true;
    }

    return false;
}

public bool TraceFilter_IgnoreSelf(int entity, int contentsMask, any data)
{
    return (entity != data);
}

public void Frame_GhostTryMaterialize(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client))
    {
        return;
    }
    if (GetEntProp(client, Prop_Send, "m_isGhost") != 1)
    {
        return;
    }

    float clearPos[3];
    if (!IsGhostPositionClear(client, clearPos))
    {
        PrintHintText(client, "当前位置空间不足，请移动或按 E 传送至安全点再复活！");
        return;
    }

    if (g_cvGhostLosCheck.BoolValue)
    {
        char blockMsg[128];
        if (CheckGhostSpawnVisibility(client, blockMsg, sizeof(blockMsg)) != 0)
        {
            PrintHintText(client, "%s", blockMsg);
            return;
        }
    }

    float curPos[3];
    GetClientAbsOrigin(client, curPos);
    if (FloatAbs(clearPos[2] - curPos[2]) > 0.5)
    {
        TeleportEntity(client, clearPos, NULL_VECTOR, NULL_VECTOR);
    }

    // Clear Coop's ghost spawn block bits and materialize cleanly via left4dhooks
    SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);
    g_bAllowPluginMaterialize[client] = true;
    int ability = L4D_MaterializeFromGhost(client);
    g_bAllowPluginMaterialize[client] = false;

    if (ability != -1 || GetEntProp(client, Prop_Send, "m_isGhost") == 0)
    {
        delete g_hGhostTimer[client];
        RequestFrame(Frame_ApplyInfectedHealth, userid);
    }
    else
    {
        PrintHintText(client, "复活失败，请移动位置或按 E 传送至附近后重试！");
    }
}

public void Frame_GhostWarpToSafeSpot(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client) || GetEntProp(client, Prop_Send, "m_isGhost") != 1)
    {
        return;
    }

    if (!WarpInfectedNearSurvivors(client, false))
    {
        PrintHintText(client, "暂未找到合适落点，请移动位置或稍后再按 E 重试！");
    }
}

public void Frame_AliveSITryFarWarp(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client) || GetEntProp(client, Prop_Send, "m_isGhost") == 1)
    {
        return;
    }
    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    bool isStuck = IsClientStuckOrUnreachable(client, 3000.0);

    if (zc == MUTINY_ZC_TANK)
    {
        if (!isStuck)
        {
            return;
        }
        if (!WarpInfectedNearSurvivors(client, false) && g_bHasNativeWarpStuck)
        {
            L4D_WarpToValidPositionIfStuck(client);
        }
        return;
    }

    float farDist = g_cvFarWarpDist.FloatValue;
    if (!isStuck && farDist <= 0.0)
    {
        return;
    }

    int nearestSurv = 0;
    float dist = GetNearestAliveSurvivorDistance(client, nearestSurv);
    if (!isStuck && dist < farDist)
    {
        return;
    }
    if (IsInfectedPinningAnyone(client))
    {
        return;
    }

    if (!isStuck)
    {
        float curPos[3];
        GetClientAbsOrigin(client, curPos);
        if (IsPositionVisibleToAnySurvivor(curPos, 0.0))
        {
            PrintHintText(client, "当前仍在生还者视线内，请先躲到掩体后再按 E 传送至生还者附近！");
            return;
        }
    }

    if (!WarpInfectedNearSurvivors(client, false))
    {
        PrintHintText(client, "暂时未找到生还者附近的隐藏落点，请稍后再按 E 重试！");
    }
}

float GetNearestAliveSurvivorDistance(int client, int &nearestSurv)
{
    nearestSurv = 0;
    float clientPos[3], survPos[3];
    GetClientAbsOrigin(client, clientPos);

    float minDist = 999999.0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, survPos);
        float d = GetVectorDistance(clientPos, survPos);
        if (d < minDist)
        {
            minDist = d;
            nearestSurv = i;
        }
    }
    return (nearestSurv > 0) ? minDist : -1.0;
}

bool IsInfectedPinningAnyone(int infected)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        if (GetEntPropEnt(i, Prop_Send, "m_tongueOwner") == infected) return true;
        if (GetEntPropEnt(i, Prop_Send, "m_pounceAttacker") == infected) return true;
        if (GetEntPropEnt(i, Prop_Send, "m_jockeyAttacker") == infected) return true;
        if (GetEntPropEnt(i, Prop_Send, "m_carryAttacker") == infected) return true;
        if (GetEntPropEnt(i, Prop_Send, "m_pummelAttacker") == infected) return true;
    }
    return false;
}

bool WarpInfectedNearSurvivors(int client, bool isAuto)
{
    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    if (zc != MUTINY_ZC_TANK && (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER))
    {
        zc = g_iTargetClass[client];
        if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
        {
            zc = MUTINY_ZC_HUNTER;
        }
    }

    int refSurvivor = FindBestAliveTeammateForTeleport(0);
    if (refSurvivor <= 0)
    {
        refSurvivor = FindRandomAliveSurvivor();
    }
    if (refSurvivor <= 0)
    {
        return false;
    }

    bool isGhost = (GetEntProp(client, Prop_Send, "m_isGhost") == 1);
    float spawnPos[3];
    if (!FindGhostSpawnNearSurvivor(refSurvivor, zc, spawnPos, isGhost))
    {
        return false;
    }

    TeleportEntity(client, spawnPos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
    g_fFarFromSurvSince[client] = 0.0;
    g_fNextFarWarpTime[client] = GetGameTime() + g_cvFarWarpCooldown.FloatValue;

    if (isAuto)
    {
        PrintHintText(client, "距离生还者过远，已自动传送至生还者附近%s！", isGhost ? "（按左键复活）" : "");
    }
    else
    {
        PrintHintText(client, "已传送至生还者附近%s！", isGhost ? "，按左键复活" : "");
    }
    return true;
}

public void Frame_GhostCycleClass(any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(client) || GetEntProp(client, Prop_Send, "m_isGhost") != 1)
    {
        return;
    }

    int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
    zc++;
    if (zc > MUTINY_ZC_CHARGER || zc < MUTINY_ZC_SMOKER)
    {
        zc = MUTINY_ZC_SMOKER;
    }
    g_iTargetClass[client] = zc;
    SafeSetInfectedClass(client, zc);
    SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);

    char zName[32];
    Mutiny_GetZombieName(zc, zName, sizeof(zName));
    PrintHintText(client, "已切换特感：[%s]（左键复活 | E 传送 | R 换特感）", zName);
}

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
            PrintToChatAll("%T %T", "Tag", LANG_SERVER, "Rescued_While_Mutiny", LANG_SERVER, i, g_iDeathCount[i], g_iMaxSpawns[i]);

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
                    PrintHintText(i, "队友已将你救活！本条特感生命结束后将自动回归幸存者。");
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

                    PrintToChatAll("%T %T", "Tag", LANG_SERVER, "Charger_OOB_Saved", LANG_SERVER, victim);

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
                    PrintHintText(i, "距离生还者过远，按 E 立即传送至附近（%d 秒后自动传送）", RoundToCeil(remain));
                }
            }
            else if (now >= g_fNextFarWarpHint[i])
            {
                g_fNextFarWarpHint[i] = now + 3.0;
                PrintHintText(i, "距离生还者过远，按 E 键可传送至生还者附近！");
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
// Core State Machine Transitions
// ============================================================================
bool IsCoreModeActive()
{
    if (!g_cvEnable.BoolValue)
    {
        return false;
    }
    if (!g_cvEnableCoop.BoolValue && !g_cvEnableRealism.BoolValue)
    {
        return false;
    }
    if (!L4D_HasMapStarted())
    {
        return true;
    }
    if (!L4D2_IsGenericCooperativeMode() || L4D_IsVersusMode())
    {
        return false;
    }
    if (L4D2_IsRealismMode())
    {
        return g_cvEnableRealism.BoolValue;
    }
    return g_cvEnableCoop.BoolValue;
}

void GetModeDisabledReason(char[] buf, int maxlen)
{
    if (!g_cvEnable.BoolValue || (!g_cvEnableCoop.BoolValue && !g_cvEnableRealism.BoolValue))
    {
        FormatEx(buf, maxlen, "反水娱乐功能当前未开启。");
        return;
    }
    if (!L4D_HasMapStarted() || !L4D2_IsGenericCooperativeMode() || L4D_IsVersusMode())
    {
        FormatEx(buf, maxlen, "本插件仅在纯战役/写实模式下生效。");
        return;
    }
    if (L4D2_IsRealismMode() && !g_cvEnableRealism.BoolValue)
    {
        FormatEx(buf, maxlen, "当前写实模式未开启反水娱乐功能。");
        return;
    }
    if (!L4D2_IsRealismMode() && !g_cvEnableCoop.BoolValue)
    {
        FormatEx(buf, maxlen, "当前普通战役模式未开启反水娱乐功能。");
        return;
    }
    FormatEx(buf, maxlen, "反水娱乐功能当前未开启。");
}

bool InternalCanTurn(int client, MutinyReason reason, int zombieClass, char[] denyReason, int maxlen, bool ignoreOptOut, bool allowDeadSurvivor)
{
    if (!IsCoreModeActive())
    {
        GetModeDisabledReason(denyReason, maxlen);
        return false;
    }
    if (!g_bRoundActive || g_bSafeRoomRecalled)
    {
        FormatEx(denyReason, maxlen, "当前回合尚未开始或已进入结算阶段。");
        return false;
    }
    if (!Mutiny_IsValidHuman(client))
    {
        FormatEx(denyReason, maxlen, "当前无法执行此操作。");
        return false;
    }
    if (g_bIsMutinied[client] || g_bReturning[client])
    {
        FormatEx(denyReason, maxlen, "你当前已经在反水状态中。");
        return false;
    }
    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        FormatEx(denyReason, maxlen, "只有幸存者阵营的玩家可以发起反水。");
        return false;
    }
    if (!allowDeadSurvivor && !IsPlayerAlive(client))
    {
        FormatEx(denyReason, maxlen, "你当前已阵亡，无法使用此方式变身。");
        return false;
    }
    if (!ignoreOptOut)
    {
        if (zombieClass == MUTINY_ZC_TANK && !g_bOptInTank[client])
        {
            FormatEx(denyReason, maxlen, "你已关闭坦克接管意愿，输入 !mpref 可重新开启。");
            return false;
        }
        if (zombieClass != MUTINY_ZC_TANK && !g_bOptIn[client])
        {
            FormatEx(denyReason, maxlen, "你已关闭特感参与意愿，输入 !mpref 可重新开启。");
            return false;
        }
    }
    if (!HasTeamLeftStartArea())
    {
        FormatEx(denyReason, maxlen, "队伍尚未离开起点安全屋，暂时不能反水。");
        return false;
    }
    if (IsInSafeRoomBlockZone())
    {
        FormatEx(denyReason, maxlen, "队伍已接近终点安全屋，暂时不能反水。");
        return false;
    }

    int humans = GetEffectiveHumanCount();
    if (zombieClass == MUTINY_ZC_TANK)
    {
        int maxTanks = g_cvTankMaxActive.IntValue;
        if (maxTanks <= 0)
        {
            FormatEx(denyReason, maxlen, "当前已关闭玩家接管坦克。");
            return false;
        }
        int activeTanks = GetActiveTankMutinyCount();
        if (activeTanks >= maxTanks)
        {
            FormatEx(denyReason, maxlen, "当前玩家控制的坦克数量已达上限 (%d/%d)。", activeTanks, maxTanks);
            return false;
        }
        if (humans < g_cvTankMinPlayers.IntValue)
        {
            FormatEx(denyReason, maxlen, "当前人数不足 %d 人，无法接管坦克。", g_cvTankMinPlayers.IntValue);
            return false;
        }
    }

    bool tankBypassSlots = (zombieClass == MUTINY_ZC_TANK && g_cvTankBypassSlotLimit.BoolValue);
    if (!tankBypassSlots)
    {
        int maxSlots = GetMaxActiveSlots();
        int occupied = GetOccupiedSlotCount();
        if (occupied >= maxSlots)
        {
            FormatEx(denyReason, maxlen, "当前特感名额已满 (%d/%d)。", occupied, maxSlots);
            return false;
        }
    }

    // Cooldown check (skip for death客串 so dead players aren't blocked from having fun)
    if (reason != MutinyReason_DeathRevenge)
    {
        float cd = g_fCooldownEnd[client] - GetGameTime();
        if (cd > 0.0)
        {
            FormatEx(denyReason, maxlen, "反水冷却中，还需等待 %.0f 秒。", cd);
            return false;
        }
    }

    return true;
}

bool InternalRequestTurn(int client, MutinyReason reason, MutinySpawnMode mode, int zombieClass, float duration, int targetBot, bool ignoreOptOut, bool allowDeadSurvivor, int maxSpawnsOverride)
{
    char deny[128];
    if (!InternalCanTurn(client, reason, zombieClass, deny, sizeof(deny), ignoreOptOut, allowDeadSurvivor))
    {
        if (deny[0] != '\0')
        {
            PrintToChat(client, "%T %s", "Tag", client, deny);
        }
        return false;
    }

    // Tank & DeathRevenge with duration <= 0.0 are explicitly unlimited (never overridden by default_duration)
    if (duration <= 0.0 && reason != MutinyReason_TankTakeOver && reason != MutinyReason_DeathRevenge)
    {
        duration = g_cvDefaultDuration.FloatValue;
    }

    // Fire Pre-Forward so modules can alter params or veto
    Action res = Plugin_Continue;
    Call_StartForward(g_fwdOnStartPre);
    Call_PushCell(client);
    Call_PushCell(reason);
    Call_PushCellRef(zombieClass);
    Call_PushFloatRef(duration);
    Call_Finish(res);
    if (res >= Plugin_Handled)
    {
        return false;
    }

    return StartMutinyBypassChecks(client, reason, mode, zombieClass, duration, targetBot, maxSpawnsOverride);
}

bool StartMutinyBypassChecks(int client, MutinyReason reason, MutinySpawnMode mode, int zombieClass, float duration, int targetBot, int maxSpawnsOverride)
{
    bool wasDead = !IsPlayerAlive(client);
    g_bIsMutinied[client]       = true;
    g_bReturning[client]        = false;
    g_bWasDeadUnrescued[client] = wasDead;
    g_bHpScaledThisLife[client] = false;
    g_eReason[client]           = reason;
    g_eSpawnMode[client]        = mode;
    g_iTargetClass[client]      = zombieClass;
    g_iTargetBotUserId[client]  = (targetBot > 0 && Mutiny_IsValidClient(targetBot)) ? GetClientUserId(targetBot) : 0;
    g_iOwnedBotUserId[client]   = 0;
    g_iDeathCount[client]       = 0;
    g_iMaxSpawns[client]        = (maxSpawnsOverride > 0) ? maxSpawnsOverride : g_cvMaxSpawns.IntValue;
    g_iTankOrigMaxHp[client]    = 0;

    // Remove any survivor highlight ornament attached to this player BEFORE leaving Team 2
    DestroySurvivorGlowFor(client);

    // Enable all-bot protection BEFORE leaving Team 2
    EnableServerProtection();

    if (!wasDead)
    {
        TakeSurvivorSnapshot(client);
        // Replace alive survivor with bot and capture exact Bot UserID via player_bot_replace
        g_bExpectingBotReplace[client] = true;
        L4D_ReplaceWithBot(client);
    }
    else
    {
        g_bHasSnapshot[client] = false;
        g_bExpectingBotReplace[client] = true;
        // Move dead survivor through Spectator first so client HUD cleanly resets before entering Team 3
        ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);
    }

    // Start overall duration timer if configured
    delete g_hDurationTimer[client];
    if (duration > 0.0)
    {
        g_fMutinyEndTime[client] = GetGameTime() + duration;
        g_hDurationTimer[client] = CreateTimer(duration, Timer_MutinyTimeout, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
    }
    else
    {
        g_fMutinyEndTime[client] = 0.0;
    }

    // Staged transition (Team 1 -> 0.15s -> Team 3 -> 0.15s -> Ghost/Tank) guarantees Infected HUD loads cleanly
    CreateTimer(0.15, Timer_EnterInfectedStep1, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);

    Call_StartForward(g_fwdOnStartPost);
    Call_PushCell(client);
    Call_PushCell(reason);
    Call_PushCell(zombieClass);
    Call_PushFloat(duration);
    Call_Finish();

    return true;
}

public Action Timer_EnterInfectedStep1(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }

    // Fallback capture in case player_bot_replace event was missed/suppressed by another plugin
    if (g_iOwnedBotUserId[client] == 0 && !g_bWasDeadUnrescued[client])
    {
        int clientUid = GetClientUserId(client);
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && IsFakeClient(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR)
            {
                if (GetEntProp(i, Prop_Send, "m_humanSpectatorUserID") == clientUid)
                {
                    g_iOwnedBotUserId[client] = GetClientUserId(i);
                    break;
                }
            }
        }
    }
    CancelClientMenu(client);
    EnsureTeam3SlotHeadroom(1);
    ChangeClientTeam(client, MUTINY_TEAM_INFECTED);
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
    ApplyClientVersusModeVisuals(client);

    // Wait 0.15s so the client receives the Team 3 snapshot and switches UI to Infected HUD BEFORE spawning
    CreateTimer(0.15, Timer_EnterInfectedStep2, userid, TIMER_FLAG_NO_MAPCHANGE);
    return Plugin_Stop;
}

public Action Timer_EnterInfectedStep2(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    g_bExpectingBotReplace[client] = false;
    if (GetClientTeam(client) != MUTINY_TEAM_INFECTED)
    {
        EnsureTeam3SlotHeadroom(1);
        ChangeClientTeam(client, MUTINY_TEAM_INFECTED);
    }

    if (g_eSpawnMode[client] == MutinySpawn_TakeOverBot)
    {
        int targetBot = GetClientOfUserId(g_iTargetBotUserId[client]);
        if (Mutiny_IsValidClient(targetBot) && IsFakeClient(targetBot) && GetClientTeam(targetBot) == MUTINY_TEAM_INFECTED && IsPlayerAlive(targetBot) && !L4D_IsPlayerIncapacitated(targetBot))
        {
            L4D_TakeOverZombieBot(client, targetBot);
            SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
            SetClientViewEntity(client, client);
            RequestFrame(Frame_ApplyInfectedHealth, userid);
            CreateTimer(0.25, Timer_VerifyTankNotStuck, userid, TIMER_FLAG_NO_MAPCHANGE);
            RestoreZMaxPlayerZombiesIfSafe();
            return Plugin_Stop;
        }
        // Target bot died before takeover completed -> safely return player
        ReturnClientToSurvivor(client, MutinyReturn_TankDead);
        return Plugin_Stop;
    }

    int zc = g_iTargetClass[client];
    if (zc < MUTINY_ZC_SMOKER || zc > MUTINY_ZC_CHARGER)
    {
        zc = GetRandomInt(MUTINY_ZC_SMOKER, MUTINY_ZC_CHARGER);
        g_iTargetClass[client] = zc;
    }

    EnterGhostStateSafely(client, zc);

    if (g_eSpawnMode[client] == MutinySpawn_Direct)
    {
        SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);
        g_bAllowPluginMaterialize[client] = true;
        L4D_MaterializeFromGhost(client);
        g_bAllowPluginMaterialize[client] = false;
        RequestFrame(Frame_ApplyInfectedHealth, userid);
    }
    return Plugin_Stop;
}

void StartGhostTimeoutTimer(int client)
{
    delete g_hGhostTimer[client];
    float gt = g_cvGhostTimeout.FloatValue;
    if (gt > 0.0)
    {
        g_hGhostTimer[client] = CreateTimer(gt, Timer_GhostTimeout, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
    }
}

public Action Timer_GhostTimeout(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Stop;
    }
    g_hGhostTimer[client] = null;

    if (!g_bRoundActive || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    if (GetClientTeam(client) == MUTINY_TEAM_INFECTED && GetEntProp(client, Prop_Send, "m_isGhost") == 1)
    {
        if (g_cvGhostTimeoutAction.IntValue == 0)
        {
            // Action 0: Auto-deploy at a valid hidden spawn spot so player doesn't get kicked back unexpectedly
            int zc = GetEntProp(client, Prop_Send, "m_zombieClass");
            float spawnPos[3];
            int refSurvivor = FindRandomAliveSurvivor();
            if (FindGhostSpawnNearSurvivor(refSurvivor, zc, spawnPos))
            {
                TeleportEntity(client, spawnPos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
            }
            SetEntProp(client, Prop_Send, "m_ghostSpawnState", 0);
            g_bAllowPluginMaterialize[client] = true;
            L4D_MaterializeFromGhost(client);
            g_bAllowPluginMaterialize[client] = false;
            PrintToChat(client, "%T 灵魂状态超时，已自动为你复活！", "Tag", client);
            RequestFrame(Frame_ApplyInfectedHealth, userid);
        }
        else
        {
            PrintToChat(client, "%T 灵魂状态超时未复活，已自动返回幸存者阵营。", "Tag", client);
            ReturnClientToSurvivor(client, MutinyReturn_GhostTimeout);
        }
    }
    return Plugin_Stop;
}

public Action Timer_MutinyTimeout(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client))
    {
        return Plugin_Stop;
    }
    g_hDurationTimer[client] = null;

    if (!g_bRoundActive || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    // If dead survivor is still unrescued and infinite-dead is enabled, extend cleanly instead of stranding
    if (g_bWasDeadUnrescued[client] && g_cvInfiniteDeadBeforeRescue.BoolValue)
    {
        return Plugin_Stop;
    }
    ReturnClientToSurvivor(client, MutinyReturn_Timeout);
    return Plugin_Stop;
}

void ReturnClientToSurvivor(int client, MutinyReturnReason returnReason)
{
    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }

    g_bReturning[client] = true;
    ClearClientTimers(client);

    // Destroy all survivor glow ornaments BEFORE leaving Team 3 so the client receives explicit entity deletion
    // packets instead of freezing dormant prop_dynamic_ornament glows in place via SetTransmit suppression.
    DestroyAllSurvivorGlows();

    // Handle active infected body cleanly before leaving Team 3
    bool shouldRestoreAITankStats = false;
    int savedTankOrigMaxHp = g_iTankOrigMaxHp[client];
    float savedTankHpRatio = 1.0;
    float savedTankPos[3];

    bool killedFirst = false;

    if (GetClientTeam(client) == MUTINY_TEAM_INFECTED && IsPlayerAlive(client))
    {
        bool isGhost = (GetEntProp(client, Prop_Send, "m_isGhost") == 1);
        int zc = GetEntProp(client, Prop_Send, "m_zombieClass");

        if (!isGhost)
        {
            // Tank hand-to-AI / timeout / manual / admin return hands Tank back to AI smoothly & restores original AI stats
            bool handTankToAI = (zc == MUTINY_ZC_TANK && returnReason != MutinyReturn_SafeRoomAllIn && returnReason != MutinyReturn_RoundEnd);
            if (handTankToAI)
            {
                if (savedTankOrigMaxHp > 0)
                {
                    int curHp = GetClientHealth(client);
                    int curMax = GetEntProp(client, Prop_Data, "m_iMaxHealth");
                    if (curMax > 0 && curHp > 0)
                    {
                        savedTankHpRatio = float(curHp) / float(curMax);
                        if (savedTankHpRatio > 1.0) savedTankHpRatio = 1.0;
                        GetClientAbsOrigin(client, savedTankPos);
                        shouldRestoreAITankStats = true;
                    }
                }
            }
            else
            {
                ForcePlayerSuicide(client);
                killedFirst = true;
            }
        }
    }

    if (shouldRestoreAITankStats)
    {
        DataPack tankDp = new DataPack();
        tankDp.WriteCell(savedTankOrigMaxHp);
        tankDp.WriteFloat(savedTankHpRatio);
        tankDp.WriteFloat(savedTankPos[0]);
        tankDp.WriteFloat(savedTankPos[1]);
        tankDp.WriteFloat(savedTankPos[2]);
        CreateTimer(0.15, Timer_RestoreAITankStats, tankDp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
    }

    // If we just killed an alive SI (potentially pinning a survivor), wait 1 frame before ChangeClientTeam to prevent crash
    if (killedFirst)
    {
        DataPack leaveDp = new DataPack();
        leaveDp.WriteCell(GetClientUserId(client));
        leaveDp.WriteCell(view_as<int>(returnReason));
        RequestFrame(Frame_FinishLeaveInfected, leaveDp);
        return;
    }

    // Clean up any held Tank rock & leftover infected ability BEFORE leaving Team 3
    // (Prevents survivor from getting stuck inside an orphaned/parented tank_rock or frozen mid-throw!)
    CleanupOwnedTankRocks(client);
    CleanupCustomAbility(client);
    ResetReturnedSurvivorMovement(client);

    // Move to Spectator first with clean snapshot spacing so HUD switches back to Survivor HUD reliably
    CancelClientMenu(client);
    ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);

    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(client));
    dp.WriteCell(view_as<int>(returnReason));
    CreateTimer(0.15, Timer_RestoreSurvivorStep1, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

public void Frame_FinishLeaveInfected(DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    MutinyReturnReason returnReason = view_as<MutinyReturnReason>(dp.ReadCell());
    delete dp;

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client))
    {
        CheckAndRestoreProtection();
        return;
    }

    CleanupOwnedTankRocks(client);
    CleanupCustomAbility(client);
    ResetReturnedSurvivorMovement(client);
    CancelClientMenu(client);
    ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);

    DataPack nextDp = new DataPack();
    nextDp.WriteCell(userid);
    nextDp.WriteCell(view_as<int>(returnReason));
    CreateTimer(0.15, Timer_RestoreSurvivorStep1, nextDp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

void ClearBotSpectatorBinding(int bot)
{
    SetEntProp(bot, Prop_Send, "m_humanSpectatorUserID", 0);
    if (HasEntProp(bot, Prop_Send, "m_humanSpectatorEntIndex"))
    {
        SetEntProp(bot, Prop_Send, "m_humanSpectatorEntIndex", -1);
    }
}

bool IsBotOwnedByIdleHuman(int bot, int excludeClient = 0)
{
    if (!Mutiny_IsValidClient(bot) || !IsFakeClient(bot) || GetClientTeam(bot) != MUTINY_TEAM_SURVIVOR)
    {
        return false;
    }
    int specUid = GetEntProp(bot, Prop_Send, "m_humanSpectatorUserID");
    if (specUid <= 0)
    {
        return false;
    }
    int specClient = GetClientOfUserId(specUid);
    if (specClient == excludeClient)
    {
        return false;
    }
    return (Mutiny_IsValidHuman(specClient) && GetClientTeam(specClient) == MUTINY_TEAM_SPECTATOR && !g_bIsMutinied[specClient]);
}

bool HasAnyIdleHumanSurvivor(int excludeClient = 0)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsBotOwnedByIdleHuman(i, excludeClient))
        {
            return true;
        }
    }
    return false;
}

bool TryTakeOverSurvivorBot(int client, int bot)
{
    if (!Mutiny_IsValidHuman(client) || !Mutiny_IsValidClient(bot) || !IsFakeClient(bot) || GetClientTeam(bot) != MUTINY_TEAM_SURVIVOR)
    {
        return false;
    }
    // NEVER steal a bot that belongs to an IDLE human survivor!
    if (IsBotOwnedByIdleHuman(bot, client))
    {
        return false;
    }

    // Tier 1A: Team 0 (Unassigned, as documented in left4dhooks.inc) -> clear spec props -> L4D_SetHumanSpec -> L4D_TakeOverBot
    ChangeClientTeam(client, 0);
    ClearBotSpectatorBinding(bot);
    L4D_SetHumanSpec(bot, client);
    L4D_TakeOverBot(client);

    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        return true;
    }

    // Tier 1B: Team 1 (Spectator) -> clear spec props -> L4D_SetHumanSpec -> L4D_TakeOverBot
    if (GetClientTeam(client) != MUTINY_TEAM_SPECTATOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);
    }
    ClearBotSpectatorBinding(bot);
    L4D_SetHumanSpec(bot, client);
    L4D_TakeOverBot(client);

    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        return true;
    }

    // Tier 1C: Only use engine "jointeam 2" when NO IDLE human survivor exists (jointeam 2 can bump IDLE players!)
    if (!HasAnyIdleHumanSurvivor(client))
    {
        ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);
        ClearBotSpectatorBinding(bot);
        L4D_SetHumanSpec(bot, client);
        FakeClientCommand(client, "jointeam 2");
    }

    return (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR);
}

void ReturnDeadPlayerToSpectator(int client, int ownedBot, MutinyReturnReason returnReason)
{
    if (GetClientTeam(client) != MUTINY_TEAM_SPECTATOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SPECTATOR);
    }
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);

    // If their dead survivor bot still exists and isn't owned by an IDLE human, bind spectator reference
    // so they can cleanly take over if teammates rescue/defib that bot later, while staying in Spectator now.
    if (Mutiny_IsValidClient(ownedBot) && IsFakeClient(ownedBot) && GetClientTeam(ownedBot) == MUTINY_TEAM_SURVIVOR
        && !IsPlayerAlive(ownedBot) && !IsBotOwnedByIdleHuman(ownedBot, client))
    {
        ClearBotSpectatorBinding(ownedBot);
        L4D_SetHumanSpec(ownedBot, client);
    }

    if (returnReason != MutinyReturn_RoundEnd && returnReason != MutinyReturn_Disconnect)
    {
        PrintToChat(client, "%T 你原本的生还者已阵亡，已为你切换至观战状态。", "Tag", client);
    }
    FinalizeReturn(client, returnReason);
}

public Action Timer_RestoreSurvivorStep1(Handle timer, DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    MutinyReturnReason returnReason = view_as<MutinyReturnReason>(dp.ReadCell());

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client))
    {
        CheckAndRestoreProtection();
        return Plugin_Stop;
    }

    // Check if the player's original survivor is dead / waiting for rescue -> switch cleanly to Spectator!
    int ownedBot = GetClientOfUserId(g_iOwnedBotUserId[client]);
    if (Mutiny_IsValidClient(ownedBot) && IsFakeClient(ownedBot) && GetClientTeam(ownedBot) == MUTINY_TEAM_SURVIVOR && !IsPlayerAlive(ownedBot))
    {
        g_bWasDeadUnrescued[client] = true;
    }

    if (g_bWasDeadUnrescued[client])
    {
        ReturnDeadPlayerToSpectator(client, ownedBot, returnReason);
        return Plugin_Stop;
    }

    // If player already returned to Survivor team (e.g. via engine auto-takeover), verify weapons & position before finalizing!
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
        SetClientViewEntity(client, client);
        if (IsPlayerAlive(client))
        {
            CopySnapshotToPostWeaponBackup(client);
            EnsureReturnedSurvivorNotAtStart(client, false, NULL_VECTOR);
            EnsureReturnedSurvivorWeapons(client, false);
            float curPos[3];
            GetClientAbsOrigin(client, curPos);
            SchedulePostReturnPosCheck(client, curPos);
        }
        FinalizeReturn(client, returnReason);
        return Plugin_Stop;
    }

    int bot = FindBestReturnBot(client);
    if (Mutiny_IsValidClient(bot) && IsFakeClient(bot) && GetClientTeam(bot) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(bot))
    {
        float botPos[3];
        GetClientAbsOrigin(bot, botPos);
        // Merge current bot's live weapons into snapshot (preserving original primary/secondary if bot lost them)
        MergeBotWeaponsIntoSnapshot(client, bot);
        CopySnapshotToPostWeaponBackup(client);

        if (TryTakeOverSurvivorBot(client, bot))
        {
            LogMessage("[Left4Mutiny] Restored %N via direct bot takeover (ownedBot=%d, usedBot=%d, alive=%d, hp=%d)",
                client, ownedBot, bot, IsPlayerAlive(client) ? 1 : 0, GetClientHealth(client));
            SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
            SetClientViewEntity(client, client);
            if (IsPlayerAlive(client))
            {
                bool drifted = EnsureReturnedSurvivorNotAtStart(client, true, botPos);
                EnsureReturnedSurvivorWeapons(client, drifted);
                SchedulePostReturnPosCheck(client, botPos);
            }
            FinalizeReturn(client, returnReason);
            return Plugin_Stop;
        }

        // Wait 0.15s for Tier 1C (jointeam 2) or retry takeover in Step 2
        DataPack dp2 = new DataPack();
        dp2.WriteCell(userid);
        dp2.WriteCell(view_as<int>(returnReason));
        dp2.WriteCell(GetClientUserId(bot));
        dp2.WriteFloat(botPos[0]);
        dp2.WriteFloat(botPos[1]);
        dp2.WriteFloat(botPos[2]);
        CreateTimer(0.15, Timer_RestoreSurvivorStep2, dp2, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
        return Plugin_Stop;
    }

    // No alive bot found (e.g. kicked by third-party multiplayer bot plugin) -> staged respawn + delayed snapshot restore
    LogMessage("[Left4Mutiny] No alive bot for %N (ownedBot=%d, foundBot=%d) -> using staged snapshot fallback",
        client, ownedBot, bot);
    CopySnapshotToPostWeaponBackup(client);
    FallbackRestoreSurvivor(client, returnReason);
    return Plugin_Stop;
}

public Action Timer_RestoreSurvivorStep2(Handle timer, DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    MutinyReturnReason returnReason = view_as<MutinyReturnReason>(dp.ReadCell());
    int savedBotUid = dp.ReadCell();
    float savedBotPos[3];
    savedBotPos[0] = dp.ReadFloat();
    savedBotPos[1] = dp.ReadFloat();
    savedBotPos[2] = dp.ReadFloat();

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client))
    {
        CheckAndRestoreProtection();
        return Plugin_Stop;
    }

    // First check: did Tier 1C (jointeam 2) or engine takeover already put player into their Survivor bot?
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(client))
    {
        LogMessage("[Left4Mutiny] Restored %N via async bot takeover (hp=%d)", client, GetClientHealth(client));
        SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
        SetClientViewEntity(client, client);
        bool drifted = EnsureReturnedSurvivorNotAtStart(client, true, savedBotPos);
        EnsureReturnedSurvivorWeapons(client, drifted);
        SchedulePostReturnPosCheck(client, savedBotPos);
        FinalizeReturn(client, returnReason);
        return Plugin_Stop;
    }

    // Retry takeover once more with saved bot or best available alive bot
    int bot = GetClientOfUserId(savedBotUid);
    if (!Mutiny_IsValidClient(bot) || !IsFakeClient(bot) || GetClientTeam(bot) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(bot))
    {
        bot = FindBestReturnBot(client);
    }

    if (Mutiny_IsValidClient(bot) && IsFakeClient(bot) && GetClientTeam(bot) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(bot))
    {
        GetClientAbsOrigin(bot, savedBotPos);
        MergeBotWeaponsIntoSnapshot(client, bot);
        CopySnapshotToPostWeaponBackup(client);
        if (TryTakeOverSurvivorBot(client, bot) && IsPlayerAlive(client))
        {
            LogMessage("[Left4Mutiny] Restored %N via step2 bot takeover (bot=%d, hp=%d)", client, bot, GetClientHealth(client));
            SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
            SetClientViewEntity(client, client);
            bool drifted = EnsureReturnedSurvivorNotAtStart(client, true, savedBotPos);
            EnsureReturnedSurvivorWeapons(client, drifted);
            SchedulePostReturnPosCheck(client, savedBotPos);
            FinalizeReturn(client, returnReason);
            return Plugin_Stop;
        }
    }

    LogMessage("[Left4Mutiny] Step2 bot takeover failed for %N (team=%d, alive=%d, bot=%d) -> staged snapshot fallback",
        client, GetClientTeam(client), IsPlayerAlive(client) ? 1 : 0, bot);
    CopySnapshotToPostWeaponBackup(client);
    FallbackRestoreSurvivor(client, returnReason);
    return Plugin_Stop;
}

void FallbackRestoreSurvivor(int client, MutinyReturnReason returnReason)
{
    if (g_bWasDeadUnrescued[client])
    {
        int ownedBot = GetClientOfUserId(g_iOwnedBotUserId[client]);
        ReturnDeadPlayerToSpectator(client, ownedBot, returnReason);
        return;
    }

    // Snapshot all currently IDLE human survivors' bot bindings before ChangeClientTeam(2)
    // so we can immediately restore any IDLE binding if the engine tries to disturb it.
    int idleHumans[MAXPLAYERS + 1];
    int idleBots[MAXPLAYERS + 1];
    int idleCount = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsBotOwnedByIdleHuman(i, client))
        {
            int specClient = GetClientOfUserId(GetEntProp(i, Prop_Send, "m_humanSpectatorUserID"));
            if (Mutiny_IsValidHuman(specClient))
            {
                idleHumans[idleCount] = GetClientUserId(specClient);
                idleBots[idleCount] = GetClientUserId(i);
                idleCount++;
            }
        }
    }

    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SURVIVOR);
    }
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
    SetClientViewEntity(client, client);

    // Re-assert IDLE human -> bot bindings immediately if still intact
    for (int k = 0; k < idleCount; k++)
    {
        int idleH = GetClientOfUserId(idleHumans[k]);
        int idleB = GetClientOfUserId(idleBots[k]);
        if (Mutiny_IsValidHuman(idleH) && GetClientTeam(idleH) == MUTINY_TEAM_SPECTATOR
            && Mutiny_IsValidClient(idleB) && IsFakeClient(idleB) && GetClientTeam(idleB) == MUTINY_TEAM_SURVIVOR)
        {
            if (GetEntProp(idleB, Prop_Send, "m_humanSpectatorUserID") != idleHumans[k])
            {
                L4D_SetHumanSpec(idleB, idleH);
            }
        }
    }

    // Staged respawn -> wait 0.15s so engine default spawn/loadout finishes BEFORE applying saved HP & weapons!
    if (!IsPlayerAlive(client))
    {
        L4D_RespawnPlayer(client, false);
    }

    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(client));
    dp.WriteCell(view_as<int>(returnReason));
    CreateTimer(0.15, Timer_FallbackApplySnapshot, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

public Action Timer_FallbackApplySnapshot(Handle timer, DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    MutinyReturnReason returnReason = view_as<MutinyReturnReason>(dp.ReadCell());

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client))
    {
        CheckAndRestoreProtection();
        return Plugin_Stop;
    }

    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SURVIVOR);
    }
    if (!g_bWasDeadUnrescued[client] && !IsPlayerAlive(client))
    {
        L4D_RespawnPlayer(client, false);
    }

    if (!g_bWasDeadUnrescued[client] && IsPlayerAlive(client))
    {
        CopySnapshotToPostWeaponBackup(client);
        RestoreSurvivorIdentity(client);
        if (g_bHasSnapshot[client])
        {
            ApplySurvivorSnapshot(client);
        }
        EnsureReturnedSurvivorWeapons(client, true);
        // ALWAYS teleport fallback-respawned survivor to their team (even if g_bHasSnapshot is false, e.g. rescued dead player!)
        float destPos[3];
        if (TeleportReturnedSurvivorToTeam(client, g_bHasSnapshot[client], g_vSnapOrigin[client], destPos))
        {
            SchedulePostReturnPosCheck(client, destPos);
        }
    }

    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);
    SetClientViewEntity(client, client);
    FinalizeReturn(client, returnReason);
    return Plugin_Stop;
}

int FindBestAliveTeammateForTeleport(int client)
{
    int bestStanding = 0;
    float bestStandingScore = -999999.0;
    int bestIncap = 0;
    float bestIncapScore = -999999.0;

    float pos[3];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == client || !IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        float score = L4D2Direct_GetFlowDistance(i);
        // Custom-map fallback: if flow distance is invalid/uncomputed, score by distance from round start origin
        if (score <= 0.0 && g_bHasRoundStartOrigin)
        {
            GetClientAbsOrigin(i, pos);
            score = GetVectorDistance(pos, g_vRoundStartOrigin);
        }

        if (!L4D_IsPlayerIncapacitated(i))
        {
            if (bestStanding == 0 || score > bestStandingScore)
            {
                bestStanding = i;
                bestStandingScore = score;
            }
        }
        else
        {
            if (bestIncap == 0 || score > bestIncapScore)
            {
                bestIncap = i;
                bestIncapScore = score;
            }
        }
    }
    return (bestStanding > 0) ? bestStanding : bestIncap;
}

bool TeleportReturnedSurvivorToTeam(int client, bool hasFallbackPos, const float fallbackPos[3], float outDestPos[3])
{
    int mate = FindBestAliveTeammateForTeleport(client);
    if (mate > 0)
    {
        GetClientAbsOrigin(mate, outDestPos);
        outDestPos[2] += 10.0;
    }
    else if (hasFallbackPos)
    {
        outDestPos[0] = fallbackPos[0];
        outDestPos[1] = fallbackPos[1];
        outDestPos[2] = fallbackPos[2] + 10.0;
    }
    else
    {
        return false;
    }

    TeleportEntity(client, outDestPos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
    return true;
}

bool EnsureReturnedSurvivorNotAtStart(int client, bool hasExpectedPos, const float expectedPos[3])
{
    float curPos[3];
    GetClientAbsOrigin(client, curPos);

    if (hasExpectedPos)
    {
        if (GetVectorDistance(curPos, expectedPos) > 350.0)
        {
            float dest[3];
            dest[0] = expectedPos[0];
            dest[1] = expectedPos[1];
            dest[2] = expectedPos[2] + 10.0;
            TeleportEntity(client, dest, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
            LogMessage("[Left4Mutiny] Corrected post-return spawn-point drift for %N -> expected bot pos", client);
            return true;
        }
    }

    // Also guard against engine spawning survivor inside the starting saferoom while teammates have moved on
    if (L4D_HasMapStarted() && HasTeamLeftStartArea() && L4D_IsInFirstCheckpoint(client))
    {
        int mate = FindBestAliveTeammateForTeleport(client);
        if (mate > 0 && !L4D_IsInFirstCheckpoint(mate))
        {
            float matePos[3];
            GetClientAbsOrigin(mate, matePos);
            if (GetVectorDistance(curPos, matePos) > 500.0)
            {
                matePos[2] += 10.0;
                TeleportEntity(client, matePos, NULL_VECTOR, view_as<float>({0.0, 0.0, 0.0}));
                LogMessage("[Left4Mutiny] Corrected saferoom-start respawn for %N -> teleported to %N", client, mate);
                return true;
            }
        }
    }
    return false;
}

void SchedulePostReturnPosCheck(int client, const float expectedPos[3])
{
    DataPack dp = new DataPack();
    dp.WriteCell(GetClientUserId(client));
    dp.WriteFloat(expectedPos[0]);
    dp.WriteFloat(expectedPos[1]);
    dp.WriteFloat(expectedPos[2]);
    CreateTimer(0.25, Timer_PostReturnPosCheck, dp, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
}

public Action Timer_PostReturnPosCheck(Handle timer, DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    float expectedPos[3];
    expectedPos[0] = dp.ReadFloat();
    expectedPos[1] = dp.ReadFloat();
    expectedPos[2] = dp.ReadFloat();

    int client = GetClientOfUserId(userid);
    if (!g_bRoundActive || !Mutiny_IsValidHuman(client) || g_bIsMutinied[client])
    {
        if (client > 0 && client <= MaxClients)
        {
            g_bHasPostWeaponBackup[client] = false;
        }
        return Plugin_Stop;
    }
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(client))
    {
        ResetReturnedSurvivorMovement(client);
        bool drifted = EnsureReturnedSurvivorNotAtStart(client, true, expectedPos);
        EnsureReturnedSurvivorWeapons(client, drifted);
        RefreshSurvivorViewModelArms(client);
    }
    g_bHasPostWeaponBackup[client] = false;
    return Plugin_Stop;
}

void RefreshSurvivorViewModelArms(int client)
{
    if (!Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(client))
    {
        return;
    }

    // 1. Clear EF_NODRAW (32) on both weapon viewmodel [0] and survivor arms viewmodel [1]
    if (HasEntProp(client, Prop_Send, "m_hViewModel"))
    {
        for (int idx = 0; idx < 2; idx++)
        {
            int vm = GetEntPropEnt(client, Prop_Send, "m_hViewModel", idx);
            if (vm > MaxClients && IsValidEntity(vm) && HasEntProp(vm, Prop_Send, "m_fEffects"))
            {
                int eff = GetEntProp(vm, Prop_Send, "m_fEffects");
                if (eff & 32)
                {
                    SetEntProp(vm, Prop_Send, "m_fEffects", eff & ~32);
                }
            }
        }
    }

    // 2. Re-apply current survivor model so the engine re-syncs first-person survivor arms model
    char curModel[128];
    GetClientModel(client, curModel, sizeof(curModel));
    if (curModel[0] != '\0')
    {
        SetEntityModel(client, curModel);
    }

    // 3. Force a seamless 1-frame weapon redeploy so the client redraws m_hViewModel[1] (arms)
    int activeWep = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon");
    int otherWep = -1;
    for (int slot = 0; slot <= 4; slot++)
    {
        int wep = GetPlayerWeaponSlot(client, slot);
        if (wep > MaxClients && IsValidEntity(wep) && wep != activeWep)
        {
            otherWep = wep;
            break;
        }
    }

    if (otherWep > MaxClients && activeWep > MaxClients && IsValidEntity(activeWep))
    {
        SetEntPropEnt(client, Prop_Send, "m_hActiveWeapon", otherWep);
        DataPack dp = new DataPack();
        dp.WriteCell(GetClientUserId(client));
        dp.WriteCell(EntIndexToEntRef(activeWep));
        RequestFrame(Frame_RestoreActiveWeapon, dp);
    }
    else if (activeWep > MaxClients && IsValidEntity(activeWep))
    {
        EquipPlayerWeapon(client, activeWep);
    }
}

public void Frame_RestoreActiveWeapon(DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    int wepRef = dp.ReadCell();
    delete dp;

    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(client))
    {
        return;
    }

    int wep = EntRefToEntIndex(wepRef);
    if (wep > MaxClients && IsValidEntity(wep))
    {
        SetEntPropEnt(client, Prop_Send, "m_hActiveWeapon", wep);
    }

    // Re-check EF_NODRAW on viewmodels after redeploy
    if (HasEntProp(client, Prop_Send, "m_hViewModel"))
    {
        for (int idx = 0; idx < 2; idx++)
        {
            int vm = GetEntPropEnt(client, Prop_Send, "m_hViewModel", idx);
            if (vm > MaxClients && IsValidEntity(vm) && HasEntProp(vm, Prop_Send, "m_fEffects"))
            {
                int eff = GetEntProp(vm, Prop_Send, "m_fEffects");
                if (eff & 32)
                {
                    SetEntProp(vm, Prop_Send, "m_fEffects", eff & ~32);
                }
            }
        }
    }
}

void CleanupOwnedTankRocks(int client)
{
    if (client <= 0 || client > MaxClients)
    {
        return;
    }

    int ability = (IsClientInGame(client) && HasEntProp(client, Prop_Send, "m_customAbility"))
        ? GetEntPropEnt(client, Prop_Send, "m_customAbility") : -1;

    int ent = -1;
    float vel[3];
    while ((ent = FindEntityByClassname(ent, "tank_rock")) != -1)
    {
        if (!IsValidEntity(ent))
        {
            continue;
        }

        int parent = HasEntProp(ent, Prop_Data, "m_hMoveParent") ? GetEntPropEnt(ent, Prop_Data, "m_hMoveParent") : -1;
        if (parent == client || (ability > MaxClients && parent == ability))
        {
            AcceptEntityInput(ent, "ClearParent");
            RemoveEntity(ent);
            continue;
        }

        int owner = HasEntProp(ent, Prop_Send, "m_hOwnerEntity") ? GetEntPropEnt(ent, Prop_Send, "m_hOwnerEntity") : -1;
        int thrower = HasEntProp(ent, Prop_Send, "m_hThrower") ? GetEntPropEnt(ent, Prop_Send, "m_hThrower") : -1;
        bool belongsToClient = (owner == client || thrower == client || (ability > MaxClients && (owner == ability || thrower == ability)));
        if (belongsToClient)
        {
            vel[0] = vel[1] = vel[2] = 0.0;
            if (HasEntProp(ent, Prop_Data, "m_vecAbsVelocity"))
            {
                GetEntPropVector(ent, Prop_Data, "m_vecAbsVelocity", vel);
            }
            else if (HasEntProp(ent, Prop_Send, "m_vecVelocity"))
            {
                GetEntPropVector(ent, Prop_Send, "m_vecVelocity", vel);
            }
            // Only remove unthrown / held / stationary rocks (do not delete a rock already flying through the air)
            if (GetVectorLength(vel) < 100.0 || GetEntityMoveType(ent) == MOVETYPE_NONE)
            {
                AcceptEntityInput(ent, "ClearParent");
                RemoveEntity(ent);
            }
        }
    }
}

void ResetReturnedSurvivorMovement(int client)
{
    if (!Mutiny_IsValidClient(client))
    {
        return;
    }

    CleanupOwnedTankRocks(client);

    if (IsPlayerAlive(client))
    {
        if (GetEntityMoveType(client) == MOVETYPE_NONE)
        {
            SetEntityMoveType(client, MOVETYPE_WALK);
        }
        int flags = GetEntityFlags(client);
        if (flags & (FL_FROZEN | FL_ATCONTROLS))
        {
            SetEntityFlags(client, flags & ~(FL_FROZEN | FL_ATCONTROLS));
        }
        if (HasEntProp(client, Prop_Send, "m_flLaggedMovementValue"))
        {
            float lm = GetEntPropFloat(client, Prop_Send, "m_flLaggedMovementValue");
            if (lm < 0.5)
            {
                SetEntPropFloat(client, Prop_Send, "m_flLaggedMovementValue", 1.0);
            }
        }
    }
}

int FindBestReturnBot(int client)
{
    // 1. Exact tracked Bot UserID (prefer alive; never steal if somehow bound to an IDLE human)
    int ownedBot = GetClientOfUserId(g_iOwnedBotUserId[client]);
    if (Mutiny_IsValidClient(ownedBot) && IsFakeClient(ownedBot) && GetClientTeam(ownedBot) == MUTINY_TEAM_SURVIVOR
        && !IsBotOwnedByIdleHuman(ownedBot, client))
    {
        return ownedBot;
    }

    int clientUid = GetClientUserId(client);
    int charMatch = 0;
    int anyAliveBot = 0;
    int anyDeadBot = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || !IsFakeClient(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR)
        {
            continue;
        }
        int botUid = GetClientUserId(i);
        // 2. Bot whose m_humanSpectatorUserID still points directly to this human
        if (GetEntProp(i, Prop_Send, "m_humanSpectatorUserID") == clientUid)
        {
            return i;
        }
        // Never take a bot owned by another mutinied player OR an IDLE human survivor!
        if (IsBotOwnedByAnyone(botUid) || IsBotOwnedByIdleHuman(i, client))
        {
            continue;
        }
        if (IsPlayerAlive(i))
        {
            // 3. Matching original survivor character (alive)
            if (g_bHasSnapshot[client] && charMatch == 0 && GetEntProp(i, Prop_Send, "m_survivorCharacter") == g_iSnapCharacter[client])
            {
                charMatch = i;
            }
            // 4. Any unowned alive survivor bot
            if (anyAliveBot == 0)
            {
                anyAliveBot = i;
            }
        }
        else if (anyDeadBot == 0)
        {
            anyDeadBot = i;
        }
    }

    if (charMatch > 0) return charMatch;
    if (anyAliveBot > 0) return anyAliveBot;
    return anyDeadBot;
}

void RestoreSurvivorIdentity(int client)
{
    if (!g_bHasSnapshot[client] || !Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        return;
    }
    if (g_iSnapCharacter[client] >= 0)
    {
        SetEntProp(client, Prop_Send, "m_survivorCharacter", g_iSnapCharacter[client]);
    }
    if (g_sSnapModel[client][0] != '\0')
    {
        char curModel[128];
        GetClientModel(client, curModel, sizeof(curModel));
        if (!StrEqual(curModel, g_sSnapModel[client], false))
        {
            if (!IsModelPrecached(g_sSnapModel[client]))
            {
                PrecacheModel(g_sSnapModel[client], true);
            }
            SetEntityModel(client, g_sSnapModel[client]);
        }
    }
}

void FinalizeReturn(int client, MutinyReturnReason returnReason)
{
    MutinyReason reason = g_eReason[client];
    int deaths = g_iDeathCount[client];

    RestoreClientGameMode(client);
    ResetReturnedSurvivorMovement(client);

    g_bIsMutinied[client]       = false;
    g_bReturning[client]        = false;
    g_bWasDeadUnrescued[client] = false;
    g_iOwnedBotUserId[client]   = 0;
    g_iTargetBotUserId[client]  = 0;
    g_iKillerUserId[client]     = 0;
    g_iTankOrigMaxHp[client]    = 0;
    g_bHasSnapshot[client]      = false;

    if (returnReason != MutinyReturn_RoundEnd && returnReason != MutinyReturn_SafeRoomAllIn)
    {
        g_fCooldownEnd[client] = GetGameTime() + g_cvGlobalCooldown.FloatValue;
    }

    Call_StartForward(g_fwdOnEnd);
    Call_PushCell(client);
    Call_PushCell(reason);
    Call_PushCell(returnReason);
    Call_PushCell(deaths);
    Call_Finish();

    CheckAndRestoreProtection();
}

public Action Timer_RestoreAITankStats(Handle timer, DataPack dp)
{
    if (!g_bRoundActive)
    {
        return Plugin_Stop;
    }
    dp.Reset();
    int origMaxHp = dp.ReadCell();
    float hpRatio = dp.ReadFloat();
    float targetPos[3];
    targetPos[0] = dp.ReadFloat();
    targetPos[1] = dp.ReadFloat();
    targetPos[2] = dp.ReadFloat();

    int bestTank = 0;
    float bestDist = 400.0;
    float pos[3];

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || !IsFakeClient(i) || GetClientTeam(i) != MUTINY_TEAM_INFECTED || !IsPlayerAlive(i))
        {
            continue;
        }
        if (GetEntProp(i, Prop_Send, "m_zombieClass") != MUTINY_ZC_TANK)
        {
            continue;
        }
        GetClientAbsOrigin(i, pos);
        float d = GetVectorDistance(pos, targetPos);
        if (d < bestDist)
        {
            bestDist = d;
            bestTank = i;
        }
    }

    if (bestTank > 0 && origMaxHp > 0)
    {
        int restoredHp = RoundToCeil(float(origMaxHp) * hpRatio);
        if (restoredHp < 1) restoredHp = 1;
        if (restoredHp > origMaxHp) restoredHp = origMaxHp;
        SetEntProp(bestTank, Prop_Data, "m_iMaxHealth", origMaxHp);
        SetEntityHealth(bestTank, restoredHp);
    }
    return Plugin_Stop;
}

void CleanupAllMutiniedOnRoundEnd(bool isMapTransition)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        if (!g_bIsMutinied[i])
        {
            if (GetClientTeam(i) == MUTINY_TEAM_INFECTED)
            {
                if (isMapTransition)
                {
                    g_bPendingTransitionRecover[i] = true;
                }
                else
                {
                    ChangeClientTeam(i, MUTINY_TEAM_SURVIVOR);
                }
            }
            continue;
        }
        MutinyReason reason = g_eReason[i];
        int deaths = g_iDeathCount[i];

        ClearClientTimers(i);
        CleanupOwnedTankRocks(i);
        RestoreClientGameMode(i);
        g_bIsMutinied[i]       = false;
        g_bReturning[i]        = false;
        g_bWasDeadUnrescued[i] = false;
        g_iOwnedBotUserId[i]   = 0;
        g_iTargetBotUserId[i]  = 0;
        g_iKillerUserId[i]     = 0;
        g_iTankOrigMaxHp[i]    = 0;
        g_bHasSnapshot[i]      = false;

        // Do NOT run ForcePlayerSuicide / Spectator hop / L4D_RespawnPlayer during map_transition!
        // Instead, mark for automatic Survivor recovery as soon as the next chapter loads.
        if (isMapTransition)
        {
            g_bPendingTransitionRecover[i] = true;
        }
        else if (GetClientTeam(i) == MUTINY_TEAM_INFECTED)
        {
            ChangeClientTeam(i, MUTINY_TEAM_SURVIVOR);
        }

        Call_StartForward(g_fwdOnEnd);
        Call_PushCell(i);
        Call_PushCell(reason);
        Call_PushCell(MutinyReturn_RoundEnd);
        Call_PushCell(deaths);
        Call_Finish();
    }
    RestoreServerProtection();
}

public Action Timer_CheckStrandedPlayers(Handle timer)
{
    if (!IsCoreModeActive() || !g_bRoundActive || !L4D_HasMapStarted())
    {
        return Plugin_Stop;
    }
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || g_bIsMutinied[i] || g_bReturning[i])
        {
            continue;
        }
        int team = GetClientTeam(i);
        if (team == MUTINY_TEAM_INFECTED || (g_bPendingTransitionRecover[i] && team != MUTINY_TEAM_SURVIVOR))
        {
            RecoverStrandedClientToSurvivor(i, true);
        }
        else if (team == MUTINY_TEAM_SURVIVOR)
        {
            g_bPendingTransitionRecover[i] = false;
        }
    }
    return Plugin_Stop;
}

public Action Timer_RecoverClientAfterLoad(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (!Mutiny_IsValidHuman(client) || !IsCoreModeActive() || g_bIsMutinied[client] || g_bReturning[client])
    {
        return Plugin_Stop;
    }
    int team = GetClientTeam(client);
    if (team == MUTINY_TEAM_INFECTED || (g_bPendingTransitionRecover[client] && team != MUTINY_TEAM_SURVIVOR))
    {
        RecoverStrandedClientToSurvivor(client, true);
    }
    else if (team == MUTINY_TEAM_SURVIVOR)
    {
        g_bPendingTransitionRecover[client] = false;
    }
    return Plugin_Stop;
}

void RecoverStrandedClientToSurvivor(int client, bool notify)
{
    if (!Mutiny_IsValidHuman(client) || g_bIsMutinied[client] || g_bReturning[client])
    {
        return;
    }
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        g_bPendingTransitionRecover[client] = false;
        g_fStrandedTeam3Since[client] = 0.0;
        return;
    }

    RestoreClientGameMode(client);
    CleanupOwnedTankRocks(client);
    CleanupCustomAbility(client);
    ResetReturnedSurvivorMovement(client);
    SetEntProp(client, Prop_Send, "m_iHideHUD", 0);

    if (GetClientTeam(client) == MUTINY_TEAM_INFECTED && IsPlayerAlive(client))
    {
        if (GetEntProp(client, Prop_Send, "m_isGhost") != 1)
        {
            ForcePlayerSuicide(client);
            DataPack dp = new DataPack();
            dp.WriteCell(GetClientUserId(client));
            dp.WriteCell(notify ? 1 : 0);
            RequestFrame(Frame_CompleteStrandedRecover, dp);
            return;
        }
    }

    CompleteStrandedRecover(client, notify);
}

public void Frame_CompleteStrandedRecover(DataPack dp)
{
    dp.Reset();
    int userid = dp.ReadCell();
    bool notify = (dp.ReadCell() != 0);
    delete dp;

    int client = GetClientOfUserId(userid);
    if (Mutiny_IsValidHuman(client) && !g_bIsMutinied[client] && !g_bReturning[client])
    {
        CompleteStrandedRecover(client, notify);
    }
}

void CompleteStrandedRecover(int client, bool notify)
{
    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        g_bPendingTransitionRecover[client] = false;
        g_fStrandedTeam3Since[client] = 0.0;
        return;
    }

    // 1. Prefer taking over an alive available Survivor Bot
    int bestBot = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && IsFakeClient(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR
            && IsPlayerAlive(i) && !IsBotOwnedByIdleHuman(i, client))
        {
            bestBot = i;
            break;
        }
    }
    // 2. Fallback to any available Survivor Bot
    if (bestBot <= 0)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && IsFakeClient(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR
                && !IsBotOwnedByIdleHuman(i, client))
            {
                bestBot = i;
                break;
            }
        }
    }

    if (bestBot > 0)
    {
        TryTakeOverSurvivorBot(client, bestBot);
    }

    // 3. Direct team switch fallback
    if (GetClientTeam(client) != MUTINY_TEAM_SURVIVOR)
    {
        ChangeClientTeam(client, MUTINY_TEAM_SURVIVOR);
    }

    if (GetClientTeam(client) == MUTINY_TEAM_SURVIVOR)
    {
        g_bPendingTransitionRecover[client] = false;
        g_fStrandedTeam3Since[client] = 0.0;
        SetEntProp(client, Prop_Send, "m_iHideHUD", 0);

        // If dead right after map transition before team leaves start area, respawn safely near a teammate
        if (!IsPlayerAlive(client) && !HasTeamLeftStartArea())
        {
            L4D_RespawnPlayer(client);
            for (int i = 1; i <= MaxClients; i++)
            {
                if (i != client && IsClientInGame(i) && GetClientTeam(i) == MUTINY_TEAM_SURVIVOR && IsPlayerAlive(i))
                {
                    float pos[3];
                    GetClientAbsOrigin(i, pos);
                    TeleportEntity(client, pos, NULL_VECTOR, NULL_VECTOR);
                    break;
                }
            }
        }

        if (notify)
        {
            PrintToChat(client, "%T 已自动为你切回幸存者阵营。", "Tag", client);
        }
        RefreshSurvivorViewModelArms(client);
        CheckAndRestoreProtection();
    }
}

void RecallAllMutinied(MutinyReturnReason reason, bool immediateCleanup)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i])
        {
            continue;
        }
        if (immediateCleanup)
        {
            ClearClientTimers(i);
            CleanupOwnedTankRocks(i);
            RestoreClientGameMode(i);
            ChangeClientTeam(i, MUTINY_TEAM_SURVIVOR);
            g_bIsMutinied[i] = false;
            g_bReturning[i] = false;
        }
        else
        {
            ReturnClientToSurvivor(i, reason);
        }
    }
}

// ============================================================================
// Server All-Bot Protection (Silent & Ref-Counted)
// ============================================================================
void EnableServerProtection()
{
    if (g_bProtectionActive)
    {
        return;
    }
    g_bProtectionActive = true;

    if (g_cvSbAllBotGame != null)
    {
        g_iOrigSbAllBotGame = g_cvSbAllBotGame.IntValue;
        SetConVarIntSilent(g_cvSbAllBotGame, 1);
    }
    if (g_cvAllowAllBotTeam != null)
    {
        g_iOrigAllowAllBotTeam = g_cvAllowAllBotTeam.IntValue;
        SetConVarIntSilent(g_cvAllowAllBotTeam, 1);
    }
    if (g_cvDirectorNoHumanZombies != null)
    {
        g_iOrigDirectorNoHumanZombies = g_cvDirectorNoHumanZombies.IntValue;
        SetConVarIntSilent(g_cvDirectorNoHumanZombies, 0);
    }
}

void CheckAndRestoreProtection()
{
    if (GetActiveMutinyCount() <= 0)
    {
        DestroyAllSurvivorGlows();
        RestoreServerProtection();
    }
}

void EnsureTeam3SlotHeadroom(int extraSlots)
{
    if (g_cvZMaxPlayerZombies == null)
    {
        return;
    }
    int needed = GetTeamClientCount(MUTINY_TEAM_INFECTED) + extraSlots;
    if (g_cvZMaxPlayerZombies.IntValue < needed)
    {
        if (!g_bZMaxZombiesBumped)
        {
            g_iOrigZMaxPlayerZombies = g_cvZMaxPlayerZombies.IntValue;
            g_bZMaxZombiesBumped = true;
        }
        SetConVarIntSilent(g_cvZMaxPlayerZombies, needed);
    }
}

void RestoreZMaxPlayerZombiesIfSafe()
{
    if (!g_bZMaxZombiesBumped || g_cvZMaxPlayerZombies == null)
    {
        return;
    }
    if (GetTeamClientCount(MUTINY_TEAM_INFECTED) <= g_iOrigZMaxPlayerZombies)
    {
        g_bZMaxZombiesBumped = false;
        SetConVarIntSilent(g_cvZMaxPlayerZombies, g_iOrigZMaxPlayerZombies);
    }
}

void RestoreServerProtection()
{
    if (g_bZMaxZombiesBumped && g_cvZMaxPlayerZombies != null)
    {
        g_bZMaxZombiesBumped = false;
        SetConVarIntSilent(g_cvZMaxPlayerZombies, g_iOrigZMaxPlayerZombies);
    }

    if (!g_bProtectionActive)
    {
        return;
    }
    g_bProtectionActive = false;

    if (g_cvSbAllBotGame != null)
    {
        SetConVarIntSilent(g_cvSbAllBotGame, g_iOrigSbAllBotGame);
    }
    if (g_cvAllowAllBotTeam != null)
    {
        SetConVarIntSilent(g_cvAllowAllBotTeam, g_iOrigAllowAllBotTeam);
    }
    if (g_cvDirectorNoHumanZombies != null)
    {
        SetConVarIntSilent(g_cvDirectorNoHumanZombies, g_iOrigDirectorNoHumanZombies);
    }
}

void SetConVarIntSilent(ConVar cv, int value)
{
    int flags = cv.Flags;
    cv.Flags = (flags & ~FCVAR_NOTIFY);
    cv.IntValue = value;
    cv.Flags = flags;
}

// ============================================================================
// Infected Versus Visuals & Climbable Ladder Guide Beams (Coop / Realism)
// ============================================================================
void ApplyClientVersusModeVisuals(int client)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return;
    }
    if (g_cvInfectedVersusHud.BoolValue && g_cvMpGameMode != null)
    {
        SendConVarValue(client, g_cvMpGameMode, "versus");
        g_bSpoofedVersusMode[client] = true;
    }
    if (g_cvSurvivorGlow.BoolValue)
    {
        if (g_cvSvDisableGlowSurvivors != null)
        {
            SendConVarValue(client, g_cvSvDisableGlowSurvivors, "0");
        }
        UpdateAllSurvivorGlows();
    }
}

void RestoreClientGameMode(int client)
{
    if (Mutiny_IsValidHuman(client) && g_cvSvDisableGlowSurvivors != null)
    {
        char origGlow[16];
        g_cvSvDisableGlowSurvivors.GetString(origGlow, sizeof(origGlow));
        if (origGlow[0] != '\0')
        {
            SendConVarValue(client, g_cvSvDisableGlowSurvivors, origGlow);
        }
    }
    if (!g_bSpoofedVersusMode[client])
    {
        return;
    }
    g_bSpoofedVersusMode[client] = false;
    if (g_cvMpGameMode != null && Mutiny_IsValidHuman(client))
    {
        char origMode[32];
        g_cvMpGameMode.GetString(origMode, sizeof(origMode));
        if (origMode[0] == '\0')
        {
            strcopy(origMode, sizeof(origMode), "coop");
        }
        SendConVarValue(client, g_cvMpGameMode, origMode);
    }
}

// ============================================================================
// Per-Team Through-Wall Survivor Highlight Glows (prop_dynamic_ornament + SetTransmit)
// ============================================================================
int ComputeSurvivorGlowColor(int survivor)
{
    int r, g, b;
    if (L4D_IsPlayerIncapacitated(survivor) || IsPlayerPinnedOrHanging(survivor))
    {
        r = 255; g = 45; b = 45;
    }
    else
    {
        int totalHp = GetClientHealth(survivor) + L4D_GetPlayerTempHealth(survivor);
        bool isBW = (GetEntProp(survivor, Prop_Send, "m_bIsOnThirdStrike") == 1);
        if (isBW || totalHp < 25)
        {
            r = 255; g = 60; b = 40;
        }
        else if (totalHp < 40)
        {
            r = 255; g = 200; b = 30;
        }
        else
        {
            r = 60; g = 255; b = 60;
        }
    }
    return (r | (g << 8) | (b << 16));
}

void CreateSurvivorGlowFor(int survivor)
{
    DestroySurvivorGlowFor(survivor);

    if (!IsClientInGame(survivor) || GetClientTeam(survivor) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(survivor))
    {
        return;
    }

    char model[128];
    GetClientModel(survivor, model, sizeof(model));
    if (model[0] == '\0')
    {
        return;
    }

    int glow = CreateEntityByName("prop_dynamic_ornament");
    if (glow == -1)
    {
        return;
    }

    DispatchKeyValue(glow, "targetname", "l4d2_mutiny_surv_glow");
    DispatchKeyValue(glow, "model", model);
    DispatchKeyValue(glow, "solid", "0");
    DispatchKeyValue(glow, "disableshadows", "1");
    DispatchSpawn(glow);

    int color = ComputeSurvivorGlowColor(survivor);
    SetEntProp(glow, Prop_Send, "m_CollisionGroup", 0);
    SetEntProp(glow, Prop_Send, "m_nSolidType", 0);
    SetEntProp(glow, Prop_Send, "m_iGlowType", 3);
    SetEntProp(glow, Prop_Send, "m_nGlowRange", 0);
    SetEntProp(glow, Prop_Send, "m_nGlowRangeMin", 0);
    SetEntProp(glow, Prop_Send, "m_glowColorOverride", color);
    AcceptEntityInput(glow, "StartGlowing");

    // Hide the duplicated mesh so ONLY the glowing silhouette renders
    SetEntityRenderMode(glow, RENDER_TRANSCOLOR);
    SetEntityRenderColor(glow, 0, 0, 0, 0);

    // Bone-merge attach to survivor so animations & crouching stay perfectly synced
    SetVariantString("!activator");
    AcceptEntityInput(glow, "SetParent", survivor);
    SetVariantString("!activator");
    AcceptEntityInput(glow, "SetAttached", survivor);

    // Use FL_EDICT_FULLCHECK so SDKHook_SetTransmit always runs (even outside PVS) and never leaks glow to Survivors
    ClearGlowEdictTransmitFlags(glow);
    SDKHook(glow, SDKHook_SetTransmit, Hook_SurvivorGlowTransmit);

    g_iSurvGlowEntRef[survivor] = EntIndexToEntRef(glow);
    g_iSurvGlowColor[survivor] = color;
    strcopy(g_sSurvGlowModel[survivor], sizeof(g_sSurvGlowModel[]), model);
}

void ClearGlowEdictTransmitFlags(int ent)
{
    int flags = GetEdictFlags(ent);
    if (flags & (FL_EDICT_ALWAYS | FL_EDICT_DONTSEND | FL_EDICT_PVSCHECK))
    {
        SetEdictFlags(ent, flags & ~(FL_EDICT_ALWAYS | FL_EDICT_DONTSEND | FL_EDICT_PVSCHECK));
    }
}

bool HasActiveTeam3MutinyHuman()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (Mutiny_IsValidHuman(i) && g_bIsMutinied[i] && !g_bReturning[i] && GetClientTeam(i) == MUTINY_TEAM_INFECTED)
        {
            return true;
        }
    }
    return false;
}

void RemoveGlowEntityCleanly(int ent)
{
    if (ent <= MaxClients || !IsValidEntity(ent))
    {
        return;
    }
    SDKUnhook(ent, SDKHook_SetTransmit, Hook_SurvivorGlowTransmit);
    SetEntProp(ent, Prop_Send, "m_iGlowType", 0);
    SetEntProp(ent, Prop_Send, "m_glowColorOverride", 0);
    AcceptEntityInput(ent, "StopGlowing");
    AcceptEntityInput(ent, "Detach");
    AcceptEntityInput(ent, "ClearParent");
    RemoveEntity(ent);
}

void DestroySurvivorGlowFor(int survivor)
{
    if (survivor <= 0 || survivor > MaxClients)
    {
        return;
    }
    if (g_iSurvGlowEntRef[survivor] != 0 && g_iSurvGlowEntRef[survivor] != INVALID_ENT_REFERENCE)
    {
        int ent = EntRefToEntIndex(g_iSurvGlowEntRef[survivor]);
        if (ent > MaxClients && IsValidEntity(ent))
        {
            RemoveGlowEntityCleanly(ent);
        }
    }
    g_iSurvGlowEntRef[survivor] = INVALID_ENT_REFERENCE;
    g_iSurvGlowColor[survivor] = 0;
    g_sSurvGlowModel[survivor][0] = '\0';
}

void DestroyAllSurvivorGlows()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_iSurvGlowEntRef[i] != INVALID_ENT_REFERENCE && g_iSurvGlowEntRef[i] != 0)
        {
            DestroySurvivorGlowFor(i);
        }
    }

    // Sweep any orphaned ornament entities created by this plugin
    int ent = -1;
    char targetname[32];
    while ((ent = FindEntityByClassname(ent, "prop_dynamic_ornament")) != -1)
    {
        if (!IsValidEntity(ent)) continue;
        GetEntPropString(ent, Prop_Data, "m_iName", targetname, sizeof(targetname));
        if (StrEqual(targetname, "l4d2_mutiny_surv_glow"))
        {
            RemoveGlowEntityCleanly(ent);
        }
    }
}

void UpdateAllSurvivorGlows()
{
    if (!HasActiveTeam3MutinyHuman())
    {
        DestroyAllSurvivorGlows();
        return;
    }

    char model[128];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            if (g_iSurvGlowEntRef[i] != INVALID_ENT_REFERENCE && g_iSurvGlowEntRef[i] != 0)
            {
                DestroySurvivorGlowFor(i);
            }
            continue;
        }

        int ent = (g_iSurvGlowEntRef[i] != 0 && g_iSurvGlowEntRef[i] != INVALID_ENT_REFERENCE)
            ? EntRefToEntIndex(g_iSurvGlowEntRef[i]) : INVALID_ENT_REFERENCE;
        GetClientModel(i, model, sizeof(model));
        if (ent <= MaxClients || !IsValidEntity(ent) || GetEntPropEnt(ent, Prop_Data, "m_hMoveParent") != i || !StrEqual(model, g_sSurvGlowModel[i], false))
        {
            CreateSurvivorGlowFor(i);
            continue;
        }

        int newColor = ComputeSurvivorGlowColor(i);
        if (newColor != g_iSurvGlowColor[i])
        {
            SetEntProp(ent, Prop_Send, "m_glowColorOverride", newColor);
            g_iSurvGlowColor[i] = newColor;
        }
        ClearGlowEdictTransmitFlags(ent);
    }
}

public Action Hook_SurvivorGlowTransmit(int entity, int client)
{
    ClearGlowEdictTransmitFlags(entity);
    if (client > 0 && client <= MaxClients && g_bIsMutinied[client] && !g_bReturning[client] && GetClientTeam(client) == MUTINY_TEAM_INFECTED)
    {
        return Plugin_Continue;
    }
    return Plugin_Handled;
}

void RestoreAllClientsGameMode()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_bSpoofedVersusMode[i])
        {
            RestoreClientGameMode(i);
        }
    }
}

public Action Timer_CacheMapLadders(Handle timer)
{
    CacheMapLadders();
    return Plugin_Stop;
}

void CacheMapLadders()
{
    g_iCachedLadderCount = 0;

    int ent = -1;
    float origin[3], mins[3], maxs[3], normal[3];
    while ((ent = FindEntityByClassname(ent, "func_simpleladder")) != -1)
    {
        if (g_iCachedLadderCount >= MAX_CACHED_LADDERS)
        {
            break;
        }
        if (!HasEntProp(ent, Prop_Send, "m_vecMins") || !HasEntProp(ent, Prop_Send, "m_vecMaxs"))
        {
            continue;
        }

        origin[0] = origin[1] = origin[2] = 0.0;
        if (HasEntProp(ent, Prop_Send, "m_vecOrigin"))
        {
            GetEntPropVector(ent, Prop_Send, "m_vecOrigin", origin);
        }
        GetEntPropVector(ent, Prop_Send, "m_vecMins", mins);
        GetEntPropVector(ent, Prop_Send, "m_vecMaxs", maxs);

        float worldMin[3], worldMax[3];
        worldMin[0] = origin[0] + mins[0];
        worldMin[1] = origin[1] + mins[1];
        worldMin[2] = origin[2] + mins[2];
        worldMax[0] = origin[0] + maxs[0];
        worldMax[1] = origin[1] + maxs[1];
        worldMax[2] = origin[2] + maxs[2];

        // Skip degenerate tiny brushes
        if ((worldMax[2] - worldMin[2]) < 24.0)
        {
            continue;
        }

        normal[0] = normal[1] = normal[2] = 0.0;
        if (HasEntProp(ent, Prop_Send, "m_climbableNormal"))
        {
            GetEntPropVector(ent, Prop_Send, "m_climbableNormal", normal);
        }

        float center[3];
        center[0] = (worldMin[0] + worldMax[0]) * 0.5;
        center[1] = (worldMin[1] + worldMax[1]) * 0.5;
        center[2] = (worldMin[2] + worldMax[2]) * 0.5;

        // Compute horizontal tangent along ladder face for left/right rail beams
        float tang[3];
        float normLenXY = SquareRoot(normal[0] * normal[0] + normal[1] * normal[1]);
        if (normLenXY > 0.01)
        {
            normal[0] /= normLenXY;
            normal[1] /= normLenXY;
            tang[0] = -normal[1];
            tang[1] =  normal[0];
            tang[2] =  0.0;
        }
        else
        {
            normal[0] = normal[1] = 0.0;
            if ((worldMax[0] - worldMin[0]) >= (worldMax[1] - worldMin[1]))
            {
                tang[0] = 1.0;
                tang[1] = 0.0;
            }
            else
            {
                tang[0] = 0.0;
                tang[1] = 1.0;
            }
            tang[2] = 0.0;
        }

        // Push beams slightly outward from wall along normal to avoid z-fighting
        float faceX = center[0] + normal[0] * 4.0;
        float faceY = center[1] + normal[1] * 4.0;
        float width = FloatAbs(tang[0]) * (worldMax[0] - worldMin[0]) + FloatAbs(tang[1]) * (worldMax[1] - worldMin[1]);
        float halfW = width * 0.42;
        if (halfW < 10.0) halfW = 10.0;
        if (halfW > 22.0) halfW = 22.0;

        int teamNum = HasEntProp(ent, Prop_Send, "m_iTeamNum") ? GetEntProp(ent, Prop_Send, "m_iTeamNum") : 0;
        // Skip survivor-only ladders (team 1) if any custom map tags them
        if (teamNum == 1)
        {
            continue;
        }

        int idx = g_iCachedLadderCount++;
        g_iLadderEntRef[idx] = EntIndexToEntRef(ent);
        g_iLadderTeam[idx] = teamNum;

        g_vLadderCenter[idx][0] = faceX;
        g_vLadderCenter[idx][1] = faceY;
        g_vLadderCenter[idx][2] = center[2];

        g_vLadderLeftBot[idx][0]  = faceX - tang[0] * halfW;
        g_vLadderLeftBot[idx][1]  = faceY - tang[1] * halfW;
        g_vLadderLeftBot[idx][2]  = worldMin[2];

        g_vLadderLeftTop[idx][0]  = g_vLadderLeftBot[idx][0];
        g_vLadderLeftTop[idx][1]  = g_vLadderLeftBot[idx][1];
        g_vLadderLeftTop[idx][2]  = worldMax[2];

        g_vLadderRightBot[idx][0] = faceX + tang[0] * halfW;
        g_vLadderRightBot[idx][1] = faceY + tang[1] * halfW;
        g_vLadderRightBot[idx][2] = worldMin[2];

        g_vLadderRightTop[idx][0] = g_vLadderRightBot[idx][0];
        g_vLadderRightTop[idx][1] = g_vLadderRightBot[idx][1];
        g_vLadderRightTop[idx][2] = worldMax[2];
    }
}

void DrawNearbyLaddersForClient(int client)
{
    float clientPos[3];
    GetClientAbsOrigin(client, clientPos);

    // Pick up to 10 closest climbable ladders within 1200 units (max 20 beams per client)
    int bestIdx[10];
    float bestDist[10];
    int found = 0;

    for (int i = 0; i < g_iCachedLadderCount; i++)
    {
        if (EntRefToEntIndex(g_iLadderEntRef[i]) == INVALID_ENT_REFERENCE)
        {
            continue;
        }
        float d = GetVectorDistance(clientPos, g_vLadderCenter[i]);
        if (d > 1200.0)
        {
            continue;
        }

        if (found < 10)
        {
            bestIdx[found] = i;
            bestDist[found] = d;
            found++;
        }
        else
        {
            int worstSlot = 0;
            for (int k = 1; k < 10; k++)
            {
                if (bestDist[k] > bestDist[worstSlot])
                {
                    worstSlot = k;
                }
            }
            if (d < bestDist[worstSlot])
            {
                bestIdx[worstSlot] = i;
                bestDist[worstSlot] = d;
            }
        }
    }

    int infectedColor[4] = {255, 110, 35, 210};
    int sharedColor[4]   = {140, 225, 255, 175};

    for (int k = 0; k < found; k++)
    {
        int idx = bestIdx[k];
        int color[4];
        if (g_iLadderTeam[idx] == 2)
        {
            color = infectedColor;
        }
        else
        {
            color = sharedColor;
        }

        TE_SetupBeamPoints(g_vLadderLeftBot[idx], g_vLadderLeftTop[idx], g_iBeamSprite, 0, 0, 0, 1.05, 2.5, 2.5, 0, 0.0, color, 0);
        TE_SendToClient(client);

        TE_SetupBeamPoints(g_vLadderRightBot[idx], g_vLadderRightTop[idx], g_iBeamSprite, 0, 0, 0, 1.05, 2.5, 2.5, 0, 0.0, color, 0);
        TE_SendToClient(client);
    }
}

// ============================================================================
// Helpers & Snapshots
// ============================================================================
int GetEffectiveHumanCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        int team = GetClientTeam(i);
        if (team == MUTINY_TEAM_SURVIVOR || g_bIsMutinied[i])
        {
            count++;
        }
    }
    return count;
}

bool IsClientTankMutiny(int client)
{
    return (g_bIsMutinied[client] && (g_eReason[client] == MutinyReason_TankTakeOver || g_iTargetClass[client] == MUTINY_ZC_TANK));
}

int GetActiveTankMutinyCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (Mutiny_IsValidHuman(i) && IsClientTankMutiny(i) && !g_bReturning[i])
        {
            count++;
        }
    }
    return count;
}

int GetActiveMutinyCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (Mutiny_IsValidHuman(i) && g_bIsMutinied[i])
        {
            count++;
        }
    }
    return count;
}

int GetOccupiedSlotCount()
{
    int count = 0;
    bool bypassTank = g_cvTankBypassSlotLimit.BoolValue;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i) || !g_bIsMutinied[i])
        {
            continue;
        }
        if (bypassTank && IsClientTankMutiny(i))
        {
            continue;
        }
        count++;
    }
    return count;
}

int GetMaxActiveSlots()
{
    int humans = GetEffectiveHumanCount();
    int divisor = g_cvPlayerDivisor.IntValue;
    if (divisor < 1) divisor = 1;

    int slots = humans / divisor;
    if (slots < 1 && g_cvAllowLowPopTest.BoolValue && humans >= 1)
    {
        slots = 1;
    }
    return slots;
}

bool HasTeamLeftStartArea()
{
    if (g_bTeamLeftSafeAreaFallback || L4D_HasAnySurvivorLeftSafeArea())
    {
        g_bTeamLeftSafeAreaFallback = true;
        return true;
    }

    // Custom-map fallback: maps without standard start-saferoom nav tags still unlock once any survivor moves out
    if (g_bHasRoundStartOrigin)
    {
        float pos[3];
        for (int i = 1; i <= MaxClients; i++)
        {
            if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
            {
                continue;
            }
            GetClientAbsOrigin(i, pos);
            if (GetVectorDistance(pos, g_vRoundStartOrigin) >= 650.0)
            {
                g_bTeamLeftSafeAreaFallback = true;
                return true;
            }
        }
    }
    return false;
}

bool IsInSafeRoomBlockZone()
{
    if (g_bSafeRoomRecalled)
    {
        return true;
    }
    if (!L4D_HasMapStarted())
    {
        return false;
    }
    // On Finale maps, survivors hold out near 90%+ flow; allow mutiny & finale Tanks until finale_vehicle_leaving
    if (L4D_IsMissionFinalMap())
    {
        return false;
    }
    float maxFlow = L4D2Direct_GetMapMaxFlowDistance();
    bool flowReliable = (maxFlow >= 1500.0);
    float blockPct = g_cvSafeRoomBlockPct.FloatValue;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        bool inFirst = L4D_IsInFirstCheckpoint(i);
        if (L4D_IsInLastCheckpoint(i) && !inFirst)
        {
            return true;
        }
        if (flowReliable && !inFirst && blockPct < 1.0)
        {
            float flow = L4D2Direct_GetFlowDistance(i);
            if (flow > 0.0 && flow <= (maxFlow * 1.15) && (flow / maxFlow) >= blockPct)
            {
                return true;
            }
        }
    }
    return false;
}

bool AreAllAliveSurvivorsInLastCheckpoint()
{
    if (!L4D_HasMapStarted() || L4D_IsMissionFinalMap())
    {
        return false;
    }
    int aliveCount = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        aliveCount++;
        if (!L4D_IsInLastCheckpoint(i) || L4D_IsInFirstCheckpoint(i))
        {
            return false;
        }
    }
    return (aliveCount > 0);
}

bool IsBotOwnedByAnyone(int botUserId)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_bIsMutinied[i] && g_iOwnedBotUserId[i] == botUserId)
        {
            return true;
        }
    }
    return false;
}

bool IsPlayerPinnedOrHanging(int client)
{
    if (GetEntProp(client, Prop_Send, "m_isHangingFromLedge") == 1) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_tongueOwner") > 0) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_pounceAttacker") > 0) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_jockeyAttacker") > 0) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_carryAttacker") > 0) return true;
    if (GetEntPropEnt(client, Prop_Send, "m_pummelAttacker") > 0) return true;
    return false;
}

bool IsValidWeaponClass(int ent, const char[] expectedClass)
{
    if (ent <= MaxClients || !IsValidEntity(ent))
    {
        return false;
    }
    char cls[64];
    GetEntityClassname(ent, cls, sizeof(cls));
    return StrEqual(cls, expectedClass);
}

void EquipWeaponEntity(int client, int wep)
{
    if (wep > MaxClients && IsValidEntity(wep))
    {
        char cls[64];
        GetEntityClassname(wep, cls, sizeof(cls));
        FakeClientCommand(client, "use %s", cls);
    }
}

int FindNeedyTeammateForMedkit(int bot, float maxRange)
{
    float botPos[3], matePos[3];
    GetClientAbsOrigin(bot, botPos);

    int best = 0;
    float bestScore = 9999.0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == bot || !IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        if (L4D_IsPlayerIncapacitated(i) || IsPlayerPinnedOrHanging(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, matePos);
        float dist = GetVectorDistance(botPos, matePos);
        if (dist > maxRange)
        {
            continue;
        }

        int realHp = GetClientHealth(i);
        int tempHp = L4D_GetPlayerTempHealth(i);
        bool isBW  = (GetEntProp(i, Prop_Send, "m_bIsOnThirdStrike") == 1);

        bool qualifies = (isBW || (realHp <= g_cvBotMedkitRealHp.IntValue && tempHp >= 10) || (realHp + tempHp) <= g_cvBotMedkitRealHp.IntValue);
        if (qualifies)
        {
            float score = float(realHp + tempHp) - (isBW ? 100.0 : 0.0);
            if (score < bestScore)
            {
                bestScore = score;
                best = i;
            }
        }
    }
    return best;
}

int FindNearbyPinningThreat(int bot, float maxRange)
{
    float botPos[3], matePos[3];
    GetClientAbsOrigin(bot, botPos);

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == bot || !IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, matePos);
        if (GetVectorDistance(botPos, matePos) > maxRange)
        {
            continue;
        }
        int attacker = GetEntPropEnt(i, Prop_Send, "m_pounceAttacker");
        if (attacker <= 0) attacker = GetEntPropEnt(i, Prop_Send, "m_jockeyAttacker");
        if (attacker <= 0) attacker = GetEntPropEnt(i, Prop_Send, "m_pummelAttacker");
        if (attacker <= 0) attacker = GetEntPropEnt(i, Prop_Send, "m_tongueOwner");
        if (Mutiny_IsValidClient(attacker) && IsPlayerAlive(attacker))
        {
            return attacker;
        }
    }
    return 0;
}

void ComputeAimAngles(int bot, int target, float ang[3])
{
    float botEye[3], targetEye[3], vec[3];
    GetClientEyePosition(bot, botEye);
    GetClientEyePosition(target, targetEye);
    MakeVectorFromPoints(botEye, targetEye, vec);
    GetVectorAngles(vec, ang);
}

void AimBotAtTarget(int bot, int target)
{
    float ang[3];
    ComputeAimAngles(bot, target, ang);
    TeleportEntity(bot, NULL_VECTOR, ang, NULL_VECTOR);
}

bool FindValidatedSafePos(int victim, float pos[3])
{
    float mins[3] = {-16.0, -16.0, 0.0};
    float maxs[3] = { 16.0,  16.0, 72.0};
    float tryPos[3];
    tryPos = pos;
    tryPos[2] += 10.0;

    Handle tr = TR_TraceHullFilterEx(tryPos, tryPos, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnorePlayers, victim);
    bool hit = TR_DidHit(tr);
    delete tr;
    if (!hit)
    {
        pos = tryPos;
        return true;
    }

    // Fallback: locate nearest alive teammate's position
    float bestDist = 999999.0;
    float matePos[3];
    bool found = false;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == victim || !IsClientInGame(i) || GetClientTeam(i) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(i) || L4D_IsPlayerIncapacitated(i))
        {
            continue;
        }
        GetClientAbsOrigin(i, matePos);
        float d = GetVectorDistance(pos, matePos);
        if (d < bestDist)
        {
            bestDist = d;
            pos = matePos;
            pos[2] += 10.0;
            found = true;
        }
    }
    return found;
}

public bool TraceFilter_IgnorePlayers(int entity, int contentsMask, any data)
{
    return (entity <= 0 || entity > MaxClients);
}

void ReadWeaponSlotName(int target, int slot, char[] outName, int maxlen, bool &isDualPistol)
{
    outName[0] = '\0';
    int wep = GetPlayerWeaponSlot(target, slot);
    if (wep <= MaxClients || !IsValidEntity(wep))
    {
        return;
    }

    char cls[64];
    GetEntityClassname(wep, cls, sizeof(cls));
    if (slot == 1)
    {
        if (StrEqual(cls, "weapon_melee", false))
        {
            if (HasEntProp(wep, Prop_Data, "m_strMapSetScriptName"))
            {
                char meleeScript[64];
                GetEntPropString(wep, Prop_Data, "m_strMapSetScriptName", meleeScript, sizeof(meleeScript));
                if (meleeScript[0] != '\0')
                {
                    strcopy(outName, maxlen, meleeScript);
                    return;
                }
            }
            // Fallback if melee script name is empty on custom maps so secondary is never lost
            strcopy(outName, maxlen, "weapon_pistol");
            return;
        }
        if (StrEqual(cls, "weapon_pistol", false) && HasEntProp(wep, Prop_Send, "m_isDualWielding"))
        {
            isDualPistol = (GetEntProp(wep, Prop_Send, "m_isDualWielding") == 1);
        }
    }
    strcopy(outName, maxlen, cls);
}

void TakeSurvivorSnapshot(int client)
{
    g_bHasSnapshot[client]         = true;
    g_iSnapHealth[client]          = GetClientHealth(client);
    g_fSnapTempHealth[client]      = L4D_GetTempHealth(client);
    g_iSnapRevives[client]         = GetEntProp(client, Prop_Send, "m_currentReviveCount");
    g_iSnapThirdStrike[client]     = GetEntProp(client, Prop_Send, "m_bIsOnThirdStrike");
    g_iSnapCharacter[client]       = GetEntProp(client, Prop_Send, "m_survivorCharacter");
    g_bSnapDualPistol[client]      = false;
    g_iSnapPrimaryClip[client]         = -1;
    g_iSnapPrimaryAmmo[client]         = -1;
    g_iSnapPrimaryUpgrades[client]     = 0;
    g_iSnapPrimaryUpgradedAmmo[client] = 0;
    GetClientModel(client, g_sSnapModel[client], sizeof(g_sSnapModel[]));
    GetClientAbsOrigin(client, g_vSnapOrigin[client]);

    for (int slot = 0; slot < 5; slot++)
    {
        bool isDual = false;
        ReadWeaponSlotName(client, slot, g_sSnapWeapons[client][slot], sizeof(g_sSnapWeapons[][]), isDual);
        if (slot == 1)
        {
            g_bSnapDualPistol[client] = isDual;
        }

        if (slot == 0)
        {
            int wep = GetPlayerWeaponSlot(client, 0);
            if (wep > MaxClients && IsValidEntity(wep))
            {
                if (HasEntProp(wep, Prop_Send, "m_iClip1"))
                {
                    g_iSnapPrimaryClip[client] = GetEntProp(wep, Prop_Send, "m_iClip1");
                }
                if (HasEntProp(wep, Prop_Send, "m_iPrimaryAmmoType"))
                {
                    int ammoType = GetEntProp(wep, Prop_Send, "m_iPrimaryAmmoType");
                    if (ammoType >= 0 && ammoType < 32)
                    {
                        g_iSnapPrimaryAmmo[client] = GetEntProp(client, Prop_Send, "m_iAmmo", _, ammoType);
                    }
                }
                if (HasEntProp(wep, Prop_Send, "m_upgradeBitVec"))
                {
                    g_iSnapPrimaryUpgrades[client] = GetEntProp(wep, Prop_Send, "m_upgradeBitVec");
                }
                if (HasEntProp(wep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded"))
                {
                    g_iSnapPrimaryUpgradedAmmo[client] = GetEntProp(wep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded");
                }
            }
        }
    }
}

void MergeBotWeaponsIntoSnapshot(int client, int bot)
{
    if (!Mutiny_IsValidClient(bot) || !IsPlayerAlive(bot))
    {
        return;
    }

    char botWep[64];
    bool botDual = false;

    // Prefer bot's current primary if present, otherwise keep player's pre-mutiny primary!
    ReadWeaponSlotName(bot, 0, botWep, sizeof(botWep), botDual);
    if (botWep[0] != '\0')
    {
        strcopy(g_sSnapWeapons[client][0], sizeof(g_sSnapWeapons[][]), botWep);
        int wep = GetPlayerWeaponSlot(bot, 0);
        if (wep > MaxClients && IsValidEntity(wep))
        {
            if (HasEntProp(wep, Prop_Send, "m_iClip1"))
            {
                g_iSnapPrimaryClip[client] = GetEntProp(wep, Prop_Send, "m_iClip1");
            }
            if (HasEntProp(wep, Prop_Send, "m_iPrimaryAmmoType"))
            {
                int ammoType = GetEntProp(wep, Prop_Send, "m_iPrimaryAmmoType");
                if (ammoType >= 0 && ammoType < 32)
                {
                    g_iSnapPrimaryAmmo[client] = GetEntProp(bot, Prop_Send, "m_iAmmo", _, ammoType);
                }
            }
            if (HasEntProp(wep, Prop_Send, "m_upgradeBitVec"))
            {
                g_iSnapPrimaryUpgrades[client] = GetEntProp(wep, Prop_Send, "m_upgradeBitVec");
            }
            if (HasEntProp(wep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded"))
            {
                g_iSnapPrimaryUpgradedAmmo[client] = GetEntProp(wep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded");
            }
        }
    }

    // Prefer bot's current secondary if present, otherwise keep original secondary
    botDual = false;
    ReadWeaponSlotName(bot, 1, botWep, sizeof(botWep), botDual);
    if (botWep[0] != '\0')
    {
        strcopy(g_sSnapWeapons[client][1], sizeof(g_sSnapWeapons[][]), botWep);
        g_bSnapDualPistol[client] = botDual;
    }

    // Update consumable slots (2..4) from bot if bot is carrying them
    for (int slot = 2; slot < 5; slot++)
    {
        bool dummy = false;
        ReadWeaponSlotName(bot, slot, botWep, sizeof(botWep), dummy);
        if (botWep[0] != '\0')
        {
            strcopy(g_sSnapWeapons[client][slot], sizeof(g_sSnapWeapons[][]), botWep);
        }
    }
    g_bHasSnapshot[client] = true;
}

void CopySnapshotToPostWeaponBackup(int client)
{
    if (!g_bHasSnapshot[client])
    {
        return;
    }
    g_bHasPostWeaponBackup[client] = true;
    g_bPostDualPistol[client]      = g_bSnapDualPistol[client];
    g_iPostPrimaryClip[client]         = g_iSnapPrimaryClip[client];
    g_iPostPrimaryAmmo[client]         = g_iSnapPrimaryAmmo[client];
    g_iPostPrimaryUpgrades[client]     = g_iSnapPrimaryUpgrades[client];
    g_iPostPrimaryUpgradedAmmo[client] = g_iSnapPrimaryUpgradedAmmo[client];
    for (int slot = 0; slot < 5; slot++)
    {
        strcopy(g_sPostWeapons[client][slot], sizeof(g_sPostWeapons[][]), g_sSnapWeapons[client][slot]);
    }
}

int GiveWeaponSlotSafely(int client, int slot, const char[] weaponName, bool isDualPistol, int clip, int ammo, int upgrades, int upgradedAmmo = 0)
{
    if (weaponName[0] == '\0')
    {
        return -1;
    }

    int newWep = GivePlayerItem(client, weaponName);
    if (newWep <= MaxClients || !IsValidEntity(newWep))
    {
        // Fallback for secondary melee scripts that fail to spawn on a map
        if (slot == 1 && !StrEqual(weaponName, "weapon_pistol", false))
        {
            newWep = GivePlayerItem(client, "weapon_pistol");
        }
        return newWep;
    }

    if (slot == 1 && isDualPistol && StrEqual(weaponName, "weapon_pistol", false))
    {
        GivePlayerItem(client, "weapon_pistol");
    }

    if (slot == 0)
    {
        if (clip >= 0 && HasEntProp(newWep, Prop_Send, "m_iClip1"))
        {
            SetEntProp(newWep, Prop_Send, "m_iClip1", clip);
        }
        if (ammo >= 0 && HasEntProp(newWep, Prop_Send, "m_iPrimaryAmmoType"))
        {
            int ammoType = GetEntProp(newWep, Prop_Send, "m_iPrimaryAmmoType");
            if (ammoType >= 0 && ammoType < 32)
            {
                SetEntProp(client, Prop_Send, "m_iAmmo", ammo, _, ammoType);
            }
        }
        if (upgrades != 0 && HasEntProp(newWep, Prop_Send, "m_upgradeBitVec"))
        {
            SetEntProp(newWep, Prop_Send, "m_upgradeBitVec", upgrades);
        }
        if (upgradedAmmo > 0 && HasEntProp(newWep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded"))
        {
            SetEntProp(newWep, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded", upgradedAmmo);
        }
    }
    return newWep;
}

void EnsureReturnedSurvivorWeapons(int client, bool restoreAllMissingSlots)
{
    if (!Mutiny_IsValidHuman(client) || GetClientTeam(client) != MUTINY_TEAM_SURVIVOR || !IsPlayerAlive(client))
    {
        return;
    }
    if (!g_bHasPostWeaponBackup[client])
    {
        // Still guarantee survivor at least has a pistol if secondary slot is completely empty
        if (GetPlayerWeaponSlot(client, 1) <= MaxClients)
        {
            GivePlayerItem(client, "weapon_pistol");
        }
        return;
    }

    // 1. Primary weapon (slot 0): if missing after return, restore saved primary weapon!
    if (GetPlayerWeaponSlot(client, 0) <= MaxClients && g_sPostWeapons[client][0][0] != '\0')
    {
        GiveWeaponSlotSafely(client, 0, g_sPostWeapons[client][0], false,
            g_iPostPrimaryClip[client], g_iPostPrimaryAmmo[client], g_iPostPrimaryUpgrades[client], g_iPostPrimaryUpgradedAmmo[client]);
        LogMessage("[Left4Mutiny] Restored missing primary weapon (%s) for %N after return", g_sPostWeapons[client][0], client);
    }

    // 2. Secondary weapon (slot 1): NEVER allow survivor to be left with empty secondary!
    int curSec = GetPlayerWeaponSlot(client, 1);
    if (curSec <= MaxClients)
    {
        if (g_sPostWeapons[client][1][0] != '\0')
        {
            GiveWeaponSlotSafely(client, 1, g_sPostWeapons[client][1], g_bPostDualPistol[client], -1, -1, 0);
        }
        if (GetPlayerWeaponSlot(client, 1) <= MaxClients)
        {
            GivePlayerItem(client, "weapon_pistol");
        }
    }
    else if (restoreAllMissingSlots && g_sPostWeapons[client][1][0] != '\0')
    {
        // If fresh-spawn gave a plain single pistol when player had a melee/magnum/dual pistols, restore it safely
        char curSecName[64];
        bool curDual = false;
        ReadWeaponSlotName(client, 1, curSecName, sizeof(curSecName), curDual);
        if (!StrEqual(curSecName, g_sPostWeapons[client][1], false) || (g_bPostDualPistol[client] && !curDual))
        {
            RemovePlayerItem(client, curSec);
            RemoveEntity(curSec);
            GiveWeaponSlotSafely(client, 1, g_sPostWeapons[client][1], g_bPostDualPistol[client], -1, -1, 0);
            if (GetPlayerWeaponSlot(client, 1) <= MaxClients)
            {
                GivePlayerItem(client, "weapon_pistol");
            }
        }
    }

    // 3. Consumables (slots 2..4): restore any missing items if player went through fresh-spawn fallback/drift
    if (restoreAllMissingSlots)
    {
        for (int slot = 2; slot < 5; slot++)
        {
            if (GetPlayerWeaponSlot(client, slot) <= MaxClients && g_sPostWeapons[client][slot][0] != '\0')
            {
                GiveWeaponSlotSafely(client, slot, g_sPostWeapons[client][slot], false, -1, -1, 0);
            }
        }
    }
}

void ApplySurvivorSnapshot(int client)
{
    if (!g_bHasSnapshot[client])
    {
        return;
    }

    int targetHp = (g_iSnapHealth[client] > 0) ? g_iSnapHealth[client] : 50;
    SetEntityHealth(client, targetHp);
    L4D_SetTempHealth(client, (g_fSnapTempHealth[client] > 0.0) ? g_fSnapTempHealth[client] : 0.0);
    SetEntProp(client, Prop_Send, "m_currentReviveCount", g_iSnapRevives[client]);
    SetEntProp(client, Prop_Send, "m_bIsOnThirdStrike", g_iSnapThirdStrike[client]);

    // Replace default loadout slots 0..4 safely (never leaving secondary empty!)
    for (int slot = 0; slot < 5; slot++)
    {
        int cur = GetPlayerWeaponSlot(client, slot);
        if (cur > MaxClients && IsValidEntity(cur))
        {
            RemovePlayerItem(client, cur);
            RemoveEntity(cur);
        }
        if (g_sSnapWeapons[client][slot][0] == '\0')
        {
            if (slot == 1)
            {
                GivePlayerItem(client, "weapon_pistol");
            }
            continue;
        }
        GiveWeaponSlotSafely(client, slot, g_sSnapWeapons[client][slot],
            (slot == 1) ? g_bSnapDualPistol[client] : false,
            g_iSnapPrimaryClip[client], g_iSnapPrimaryAmmo[client], g_iSnapPrimaryUpgrades[client], g_iSnapPrimaryUpgradedAmmo[client]);
        if (slot == 1 && GetPlayerWeaponSlot(client, 1) <= MaxClients)
        {
            GivePlayerItem(client, "weapon_pistol");
        }
    }
}

void ClearClientTimers(int client)
{
    delete g_hDurationTimer[client];
    delete g_hGhostTimer[client];
    delete g_hRespawnTimer[client];
}

void ResetClientState(int client)
{
    ClearClientTimers(client);
    g_bIsMutinied[client]           = false;
    g_bReturning[client]            = false;
    g_bExpectingBotReplace[client]  = false;
    g_bWasDeadUnrescued[client]     = false;
    g_bHpScaledThisLife[client]     = false;
    g_bAllowPluginMaterialize[client] = false;
    g_bSpoofedVersusMode[client]    = false;
    g_bSuppressNextSIDeath[client]  = false;
    g_iRespawnCountdown[client]     = 0;
    g_fNextGhostWarp[client]        = 0.0;
    g_fNextGhostClassSwitch[client] = 0.0;
    g_fNextGhostAttack[client]      = 0.0;
    g_fGhostEnterTime[client]       = 0.0;
    g_fFarFromSurvSince[client]     = 0.0;
    g_fNextFarWarpTime[client]      = 0.0;
    g_fNextFarWarpHint[client]      = 0.0;
    g_fStrandedTeam3Since[client]   = 0.0;
    g_fNextStrandedRecover[client]  = 0.0;
    g_iLastButtons[client]          = 0;
    g_eReason[client]               = MutinyReason_Unknown;
    g_eSpawnMode[client]            = MutinySpawn_Ghost;
    g_iTargetClass[client]          = 0;
    g_iTargetBotUserId[client]      = 0;
    g_iOwnedBotUserId[client]       = 0;
    g_iKillerUserId[client]         = 0;
    g_iDeathCount[client]           = 0;
    g_iMaxSpawns[client]            = 2;
    g_iTankOrigMaxHp[client]        = 0;
    g_fCooldownEnd[client]          = 0.0;
    g_fMutinyEndTime[client]        = 0.0;
    g_bHasSnapshot[client]          = false;
    g_bSnapDualPistol[client]       = false;
    g_bHasPostWeaponBackup[client]  = false;
    g_bPostDualPistol[client]       = false;
    g_iSnapCharacter[client]        = -1;
    g_sSnapModel[client][0]         = '\0';
    g_bHasSafePos[client]           = false;
    g_fLastChargedTime[client]      = 0.0;
    g_iLastChargerUserId[client]    = 0;
    g_bPendingOOBSave[client]       = false;
    g_fBotNextHealCheck[client]     = 0.0;
    g_iBotForceAttackFrames[client] = 0;
}

void ResetAllStates(bool resetCooldown)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        float savedCd = g_fCooldownEnd[i];
        ResetClientState(i);
        if (!resetCooldown)
        {
            g_fCooldownEnd[i] = savedCd;
        }
    }
}

// ============================================================================
// Native Implementations
// ============================================================================
public int Native_IsEnabled(Handle plugin, int numParams)
{
    return IsCoreModeActive();
}

public int Native_CanTurn(Handle plugin, int numParams)
{
    int client             = GetNativeCell(1);
    MutinyReason reason    = view_as<MutinyReason>(GetNativeCell(2));
    int zombieClass        = GetNativeCell(3);
    int maxlen             = GetNativeCell(5);
    bool ignoreOptOut      = view_as<bool>(GetNativeCell(6));
    bool allowDeadSurvivor = view_as<bool>(GetNativeCell(7));

    char deny[192];
    deny[0] = '\0';
    bool ok = InternalCanTurn(client, reason, zombieClass, deny, sizeof(deny), ignoreOptOut, allowDeadSurvivor);
    if (maxlen > 0)
    {
        SetNativeString(4, deny, maxlen);
    }
    return ok;
}

public int Native_RequestTurn(Handle plugin, int numParams)
{
    int client             = GetNativeCell(1);
    MutinyReason reason    = view_as<MutinyReason>(GetNativeCell(2));
    MutinySpawnMode mode   = view_as<MutinySpawnMode>(GetNativeCell(3));
    int zombieClass        = GetNativeCell(4);
    float duration         = GetNativeCell(5);
    int targetBot          = GetNativeCell(6);
    bool ignoreOptOut      = view_as<bool>(GetNativeCell(7));
    bool allowDeadSurvivor = view_as<bool>(GetNativeCell(8));
    int maxSpawnsOverride  = GetNativeCell(9);

    return InternalRequestTurn(client, reason, mode, zombieClass, duration, targetBot, ignoreOptOut, allowDeadSurvivor, maxSpawnsOverride);
}

public int Native_ForceReturn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    MutinyReturnReason reason = view_as<MutinyReturnReason>(GetNativeCell(2));
    if (!Mutiny_IsValidHuman(client) || !g_bIsMutinied[client])
    {
        return false;
    }
    ReturnClientToSurvivor(client, reason);
    return true;
}

public int Native_NotifyPreMutiny(Handle plugin, int numParams)
{
    int client          = GetNativeCell(1);
    MutinyReason reason = view_as<MutinyReason>(GetNativeCell(2));
    int zombieClass     = GetNativeCell(3);
    float delaySeconds  = GetNativeCell(4);

    Call_StartForward(g_fwdOnPreAnnounce);
    Call_PushCell(client);
    Call_PushCell(reason);
    Call_PushCell(zombieClass);
    Call_PushFloat(delaySeconds);
    Call_Finish();
    return 0;
}

public int Native_IsMutinied(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_bIsMutinied[client] : false;
}

public int Native_GetActiveCount(Handle plugin, int numParams)
{
    return GetOccupiedSlotCount();
}

public int Native_GetMaxActiveSlots(Handle plugin, int numParams)
{
    return GetMaxActiveSlots();
}

public int Native_GetEffectiveHumanCount(Handle plugin, int numParams)
{
    return GetEffectiveHumanCount();
}

public any Native_GetRemainingCooldown(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    if (client <= 0 || client > MaxClients) return 0.0;
    float left = g_fCooldownEnd[client] - GetGameTime();
    return (left > 0.0) ? left : 0.0;
}

public int Native_GetClientOptIn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_bOptIn[client] : false;
}

public int Native_SetClientOptIn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    bool optIn = view_as<bool>(GetNativeCell(2));
    if (Mutiny_IsValidHuman(client))
    {
        g_bOptIn[client] = optIn;
        SaveClientOptInPreferences(client);
    }
    return 0;
}

public int Native_GetClientTankOptIn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_bOptInTank[client] : false;
}

public int Native_SetClientTankOptIn(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    bool optIn = view_as<bool>(GetNativeCell(2));
    if (Mutiny_IsValidHuman(client))
    {
        g_bOptInTank[client] = optIn;
        SaveClientOptInPreferences(client);
    }
    return 0;
}

public int Native_IsTargetBotReserved(Handle plugin, int numParams)
{
    int bot = GetNativeCell(1);
    if (!Mutiny_IsValidClient(bot)) return false;
    int botUid = GetClientUserId(bot);
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_bIsMutinied[i] && g_iTargetBotUserId[i] == botUid)
        {
            return true;
        }
    }
    return false;
}

public int Native_GetOwnedSurvivorBot(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    if (client <= 0 || client > MaxClients || !g_bIsMutinied[client]) return 0;
    int bot = GetClientOfUserId(g_iOwnedBotUserId[client]);
    return (Mutiny_IsValidClient(bot) && IsFakeClient(bot)) ? bot : 0;
}

public int Native_GetReason(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? view_as<int>(g_eReason[client]) : view_as<int>(MutinyReason_Unknown);
}

public int Native_GetDeathCount(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_iDeathCount[client] : 0;
}

public int Native_GetMaxSpawns(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_iMaxSpawns[client] : 0;
}

public int Native_IsDeadUnrescued(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_bWasDeadUnrescued[client] : false;
}

public int Native_SetKillerUserId(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    int killerUid = GetNativeCell(2);
    if (client > 0 && client <= MaxClients)
    {
        g_iKillerUserId[client] = killerUid;
    }
    return 0;
}

public int Native_GetKillerUserId(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return (client > 0 && client <= MaxClients) ? g_iKillerUserId[client] : 0;
}

public int Native_IsInSafeRoomBlockZone(Handle plugin, int numParams)
{
    return IsInSafeRoomBlockZone();
}
