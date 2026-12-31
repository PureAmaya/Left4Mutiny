#if defined _l4d2_mutiny_included
 #endinput
#endif
#define _l4d2_mutiny_included

#define L4D2_MUTINY_VERSION "1.0.0-pre.2"

// Team constants
#define MUTINY_TEAM_SPECTATOR 1
#define MUTINY_TEAM_SURVIVOR  2
#define MUTINY_TEAM_INFECTED  3

// L4D2 Zombie Class IDs
#define MUTINY_ZC_SMOKER      1
#define MUTINY_ZC_BOOMER      2
#define MUTINY_ZC_HUNTER      3
#define MUTINY_ZC_SPITTER     4
#define MUTINY_ZC_JOCKEY      5
#define MUTINY_ZC_CHARGER     6
#define MUTINY_ZC_TANK        8

enum MutinyReason
{
    MutinyReason_Unknown = 0,
    MutinyReason_Voluntary,       // 存活主动申请反水
    MutinyReason_TankTakeOver,    // 接管 AI 坦克
    MutinyReason_DeathRevenge,    // 死后特感客串（任意死亡或被黑死复仇）
    MutinyReason_FFKing,          // 挨友伤最高反击
    MutinyReason_Custom = 100     // 预留给后续自定义娱乐子插件
};

enum MutinySpawnMode
{
    MutinySpawn_Ghost = 0,        // 灵魂态自选位置生成
    MutinySpawn_Direct,           // 直接生成指定特感
    MutinySpawn_TakeOverBot       // 接管场上已有特感 / Tank Bot
};

enum MutinyReturnReason
{
    MutinyReturn_Unknown = 0,
    MutinyReturn_MaxSpawns,       // 特感死亡次数达到最大限制
    MutinyReturn_Timeout,         // 扮演限时到期
    MutinyReturn_Manual,          // 玩家主动 !mback / !mcancel 回归
    MutinyReturn_SafeRoomAllIn,   // 存活幸存者全员进入终点安全屋（安全回收参与结算）
    MutinyReturn_RoundEnd,        // 回合结束 / 换图 / 团灭
    MutinyReturn_AdminForce,      // 管理员强制召回
    MutinyReturn_GhostTimeout,    // 灵魂态超时未生成
    MutinyReturn_TankDead,        // 接管的坦克阵亡
    MutinyReturn_TankHandToAI,    // 玩家主动将坦克交还给 AI（或转交中转）
    MutinyReturn_Disconnect       // 玩家断线
};

/**
 * 查询核心统一总开关 l4d2_mutiny_enable 当前是否开启
 */
native bool Mutiny_IsEnabled();

/**
 * 检查玩家当前是否满足反水条件（人数/名额/冷却/禁区/意愿/游戏模式）
 *
 * @param client              目标玩家索引
 * @param reason              触发原因
 * @param zombieClass         目标特感类型（MUTINY_ZC_*，0表示任意普通特感）
 * @param denyReason          若被拒绝，写入可读原因（可为空字符串）
 * @param maxlen              denyReason 缓冲区大小
 * @param ignoreOptOut        是否忽略个人关闭意愿（强制类扩展模块可用）
 * @param allowDeadSurvivor   是否允许已死亡幸存者触发（如死后客串）
 * @return                    true 允许，false 拒绝
 */
native bool Mutiny_CanTurn(
    int client,
    MutinyReason reason,
    int zombieClass,
    char[] denyReason = "",
    int maxlen = 0,
    bool ignoreOptOut = false,
    bool allowDeadSurvivor = false
);

/**
 * 发起临时反水闭环：存档/托管原幸存者 -> 切入感染者阵营 -> 生成/接管特感
 *
 * @param client              目标玩家索引
 * @param reason              触发原因
 * @param mode                生成模式（Ghost / Direct / TakeOverBot）
 * @param zombieClass         目标特感类型（MUTINY_ZC_*）
 * @param duration            最长持续秒数（<= 0.0 使用 Core 默认时长；仅靠命数可设较大值）
 * @param targetBot           TakeOverBot 模式下的目标特感/Tank Bot 索引
 * @param ignoreOptOut        是否忽略个人关闭意愿
 * @param allowDeadSurvivor   是否允许已死亡幸存者触发
 * @param maxSpawnsOverride   覆盖最大特感死亡/复活次数（<= 0 使用 Core 默认值）
 * @return                    true 成功进入反水流程，false 失败
 */
native bool Mutiny_RequestTurn(
    int client,
    MutinyReason reason,
    MutinySpawnMode mode,
    int zombieClass,
    float duration = 0.0,
    int targetBot = 0,
    bool ignoreOptOut = false,
    bool allowDeadSurvivor = false,
    int maxSpawnsOverride = 0
);

/**
 * 强制将正在反水的玩家安全切回幸存者阵营
 */
native bool Mutiny_ForceReturn(int client, MutinyReturnReason reason);

/**
 * 广播“即将变为感染者”的预告通知（供主动反水延迟变身等模块触发播报引擎）
 */
native void Mutiny_NotifyPreMutiny(int client, MutinyReason reason, int zombieClass, float delaySeconds);

/**
 * 查询玩家当前是否处于反水状态
 */
native bool Mutiny_IsMutinied(int client);

/**
 * 获取当前正在扮演特感的人类玩家数量
 */
native int Mutiny_GetActiveCount();

/**
 * 获取当前动态允许的最大同时特感名额（默认 = floor(有效人类玩家数 / 3)）
 */
native int Mutiny_GetMaxActiveSlots();

/**
 * 获取当前参与游戏的有效人类玩家总数（Team 2 人类 + 反水中的 Team 3 人类）
 */
native int Mutiny_GetEffectiveHumanCount();

/**
 * 查询玩家剩余全局冷却秒数
 */
native float Mutiny_GetRemainingCooldown(int client);

/**
 * 查询玩家个人普通特感参与意愿开关（true = 愿意接收普通特感邀请/触发）
 */
native bool Mutiny_GetClientOptIn(int client);

/**
 * 设置玩家个人普通特感参与意愿开关（持久化保存到 ClientPrefs Cookie）
 */
native void Mutiny_SetClientOptIn(int client, bool optIn);

/**
 * 查询玩家个人坦克接管意愿开关（true = 愿意被分配/转交坦克）
 */
native bool Mutiny_GetClientTankOptIn(int client);

/**
 * 设置玩家个人坦克接管意愿开关（持久化保存到 ClientPrefs Cookie）
 */
native void Mutiny_SetClientTankOptIn(int client, bool optIn);

/**
 * 查询指定特感/坦克 Bot 是否已被某个反水流程（如管理员强制变身）预定接管
 */
native bool Mutiny_IsTargetBotReserved(int bot);

/**
 * 获取反水玩家对应的原托管幸存者 Bot 索引（无效/不存在时返回 0）
 */
native int Mutiny_GetOwnedSurvivorBot(int client);

/**
 * 获取玩家当前反水原因
 */
native MutinyReason Mutiny_GetReason(int client);

/**
 * 获取玩家本次反水已累计的特感死亡次数
 */
native int Mutiny_GetDeathCount(int client);

/**
 * 获取玩家本次反水的最大特感死亡次数限制
 */
native int Mutiny_GetMaxSpawns(int client);

/**
 * 查询反水玩家是否处于“原幸存者死亡且尚未被队友救活”状态
 */
native bool Mutiny_IsDeadUnrescued(int client);

/**
 * 记录“仇人”UserID（用于死后复仇彩蛋播报）
 */
native void Mutiny_SetKillerUserId(int client, int killerUserId);

/**
 * 读取“仇人”UserID（无仇人返回 0）
 */
native int Mutiny_GetKillerUserId(int client);

/**
 * 检查全员是否处于终点安全屋禁区或安全屋已触发回收
 */
native bool Mutiny_IsInSafeRoomBlockZone();

/**
 * 统一总开关 l4d2_mutiny_enable 发生变化时广播（用于不关服一键关闭/恢复所有子模块）
 */
forward void Mutiny_OnEnableChanged(bool enabled);

/**
 * 反水开始前回调：可修改特感类型、时长，或返回 Plugin_Handled / Plugin_Stop 拦截
 */
forward Action Mutiny_OnStartPre(int client, MutinyReason reason, int &zombieClass, float &duration);

/**
 * 反水成功后广播（用于播报、音效、统计）
 */
forward void Mutiny_OnStartPost(int client, MutinyReason reason, int zombieClass, float duration);

/**
 * 玩家即将反水的预告广播（由 Mutiny_NotifyPreMutiny 触发）
 */
forward void Mutiny_OnPreAnnounce(int client, MutinyReason reason, int zombieClass, float delaySeconds);

/**
 * 反水结束并归还幸存者后广播
 */
forward void Mutiny_OnEnd(int client, MutinyReason reason, MutinyReturnReason returnReason, int deathCount);

/**
 * 当 Charger 撞飞地图外防秒杀保护触发、将受害者安全拉回倒地求助时广播
 */
forward void Mutiny_OnChargerOOBSaved(int victim, int charger);

/**
 * 当死后客串玩家在特感期间被队友救活（转为 AI 暂代托管）时广播
 */
forward void Mutiny_OnDeadRescuedWhileMutinied(int client, int bot, int currentDeaths, int maxSpawns);

stock bool Mutiny_IsValidClient(int client)
{
    return (client > 0 && client <= MaxClients && IsClientInGame(client));
}

stock bool Mutiny_IsValidHuman(int client)
{
    return (Mutiny_IsValidClient(client) && !IsFakeClient(client));
}

stock bool Mutiny_IsCoreAvailable()
{
    return (LibraryExists("l4d2_mutiny_core") && Mutiny_IsEnabled());
}

stock void Mutiny_ApplyColors(char[] buffer, int maxlen)
{
    ReplaceString(buffer, maxlen, "{default}", "\x01");
    ReplaceString(buffer, maxlen, "{team}",    "\x03");
    ReplaceString(buffer, maxlen, "{green}",   "\x04");
    ReplaceString(buffer, maxlen, "{olive}",   "\x05");
}

stock void Mutiny_PrintToChat(int client, const char[] format, any ...)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return;
    }
    char buffer[512];
    SetGlobalTransTarget(client);
    VFormat(buffer, sizeof(buffer), format, 3);
    Mutiny_ApplyColors(buffer, sizeof(buffer));
    PrintToChat(client, "%s", buffer);
}

stock void Mutiny_PrintToChatTag(int client, const char[] format, any ...)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return;
    }
    char tag[64], body[448], out[512];
    FormatEx(tag, sizeof(tag), "%T", "Tag", client);
    SetGlobalTransTarget(client);
    VFormat(body, sizeof(body), format, 3);
    FormatEx(out, sizeof(out), "%s %s", tag, body);
    Mutiny_ApplyColors(out, sizeof(out));
    PrintToChat(client, "%s", out);
}

stock void Mutiny_PrintToChatAll(const char[] format, any ...)
{
    char buffer[512];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        SetGlobalTransTarget(i);
        VFormat(buffer, sizeof(buffer), format, 2);
        Mutiny_ApplyColors(buffer, sizeof(buffer));
        PrintToChat(i, "%s", buffer);
    }
}

stock void Mutiny_PrintToChatAllTag(const char[] format, any ...)
{
    char tag[64], body[448], out[512];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        FormatEx(tag, sizeof(tag), "%T", "Tag", i);
        SetGlobalTransTarget(i);
        VFormat(body, sizeof(body), format, 2);
        FormatEx(out, sizeof(out), "%s %s", tag, body);
        Mutiny_ApplyColors(out, sizeof(out));
        PrintToChat(i, "%s", out);
    }
}

stock void Mutiny_PrintHintText(int client, const char[] format, any ...)
{
    if (!Mutiny_IsValidHuman(client))
    {
        return;
    }
    char buffer[512];
    SetGlobalTransTarget(client);
    VFormat(buffer, sizeof(buffer), format, 3);
    PrintHintText(client, "%s", buffer);
}

stock void Mutiny_PrintHintTextToAll(const char[] format, any ...)
{
    char buffer[512];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        SetGlobalTransTarget(i);
        VFormat(buffer, sizeof(buffer), format, 2);
        PrintHintText(i, "%s", buffer);
    }
}

stock void Mutiny_PrintCenterTextAll(const char[] format, any ...)
{
    char buffer[512];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!Mutiny_IsValidHuman(i))
        {
            continue;
        }
        SetGlobalTransTarget(i);
        VFormat(buffer, sizeof(buffer), format, 2);
        PrintCenterText(i, "%s", buffer);
    }
}

stock void Mutiny_AddMenuItemT(Menu menu, const char[] info, int client, const char[] phrase, any ...)
{
    char label[128];
    SetGlobalTransTarget(client);
    VFormat(label, sizeof(label), phrase, 5);
    menu.AddItem(info, label);
}

stock void Mutiny_GetZombieName(int zombieClass, char[] buffer, int maxlen)
{
    switch (zombieClass)
    {
        case MUTINY_ZC_SMOKER:  strcopy(buffer, maxlen, "Smoker");
        case MUTINY_ZC_BOOMER:  strcopy(buffer, maxlen, "Boomer");
        case MUTINY_ZC_HUNTER:  strcopy(buffer, maxlen, "Hunter");
        case MUTINY_ZC_SPITTER: strcopy(buffer, maxlen, "Spitter");
        case MUTINY_ZC_JOCKEY:  strcopy(buffer, maxlen, "Jockey");
        case MUTINY_ZC_CHARGER: strcopy(buffer, maxlen, "Charger");
        case MUTINY_ZC_TANK:    strcopy(buffer, maxlen, "Tank");
        default:                strcopy(buffer, maxlen, "特感");
    }
}

#if !defined L4D2_MUTINY_CORE_BUILD
public SharedPlugin __pl_l4d2_mutiny_core =
{
    name = "l4d2_mutiny_core",
    file = "l4d2_mutiny_core.smx",
#if defined L4D2_MUTINY_STRICT_REQUIRE
    required = 1,
#else
    required = 0,
#endif
};

#if !defined L4D2_MUTINY_STRICT_REQUIRE
public void __pl_l4d2_mutiny_core_SetNTVOptional()
{
    MarkNativeAsOptional("Mutiny_IsEnabled");
    MarkNativeAsOptional("Mutiny_CanTurn");
    MarkNativeAsOptional("Mutiny_RequestTurn");
    MarkNativeAsOptional("Mutiny_ForceReturn");
    MarkNativeAsOptional("Mutiny_NotifyPreMutiny");
    MarkNativeAsOptional("Mutiny_IsMutinied");
    MarkNativeAsOptional("Mutiny_GetActiveCount");
    MarkNativeAsOptional("Mutiny_GetMaxActiveSlots");
    MarkNativeAsOptional("Mutiny_GetEffectiveHumanCount");
    MarkNativeAsOptional("Mutiny_GetRemainingCooldown");
    MarkNativeAsOptional("Mutiny_GetClientOptIn");
    MarkNativeAsOptional("Mutiny_SetClientOptIn");
    MarkNativeAsOptional("Mutiny_GetClientTankOptIn");
    MarkNativeAsOptional("Mutiny_SetClientTankOptIn");
    MarkNativeAsOptional("Mutiny_IsTargetBotReserved");
    MarkNativeAsOptional("Mutiny_GetOwnedSurvivorBot");
    MarkNativeAsOptional("Mutiny_GetReason");
    MarkNativeAsOptional("Mutiny_GetDeathCount");
    MarkNativeAsOptional("Mutiny_GetMaxSpawns");
    MarkNativeAsOptional("Mutiny_IsDeadUnrescued");
    MarkNativeAsOptional("Mutiny_SetKillerUserId");
    MarkNativeAsOptional("Mutiny_GetKillerUserId");
    MarkNativeAsOptional("Mutiny_IsInSafeRoomBlockZone");
}
#endif
#endif
