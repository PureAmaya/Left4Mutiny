// Left4Mutiny Core Submodule: Optional GitHub Releases Update Checker (SteamWorks, zero hard dependency)

#define L4M_UPDATE_API_URL   "https://api.github.com/repos/PureAmaya/Left4Mutiny/releases?per_page=1"
#define L4M_RELEASE_PAGE_URL "https://github.com/PureAmaya/Left4Mutiny/releases"
#define L4M_SW_HTTP_GET      1
#define L4M_SW_HTTP_200_OK   200

// Optional SteamWorks HTTP natives (marked optional in AskPluginLoad2; silently skipped if SteamWorks is not installed)
native Handle SteamWorks_CreateHTTPRequest(int method, const char[] sURL);
native bool SteamWorks_SetHTTPRequestHeaderValue(Handle hHandle, const char[] sName, const char[] sValue);
native bool SteamWorks_SetHTTPRequestUserAgentInfo(Handle hHandle, const char[] sUserAgentInfo);
native bool SteamWorks_SetHTTPCallbacks(Handle hHandle, Function fCompleted = INVALID_FUNCTION, Function fHeaders = INVALID_FUNCTION, Function fData = INVALID_FUNCTION, Handle hCalling = null);
native bool SteamWorks_SendHTTPRequest(Handle hRequest);
native bool SteamWorks_GetHTTPResponseBodySize(Handle hRequest, int &size);
native bool SteamWorks_GetHTTPResponseBodyData(Handle hRequest, char[] sBody, int length);

bool  g_bHasSteamWorksHTTP = false;
bool  g_bUpdateAvailable = false;
char  g_sLatestVersionTag[32];
int   g_iLastUpdateCheckTime = 0;

void MarkUpdateCheckNativesOptional()
{
    MarkNativeAsOptional("SteamWorks_CreateHTTPRequest");
    MarkNativeAsOptional("SteamWorks_SetHTTPRequestHeaderValue");
    MarkNativeAsOptional("SteamWorks_SetHTTPRequestUserAgentInfo");
    MarkNativeAsOptional("SteamWorks_SetHTTPCallbacks");
    MarkNativeAsOptional("SteamWorks_SendHTTPRequest");
    MarkNativeAsOptional("SteamWorks_GetHTTPResponseBodySize");
    MarkNativeAsOptional("SteamWorks_GetHTTPResponseBodyData");
}

void DetectUpdateCheckSupport()
{
    g_bHasSteamWorksHTTP = (
        GetFeatureStatus(FeatureType_Native, "SteamWorks_CreateHTTPRequest") == FeatureStatus_Available
        && GetFeatureStatus(FeatureType_Native, "SteamWorks_SetHTTPCallbacks") == FeatureStatus_Available
        && GetFeatureStatus(FeatureType_Native, "SteamWorks_SendHTTPRequest") == FeatureStatus_Available
        && GetFeatureStatus(FeatureType_Native, "SteamWorks_GetHTTPResponseBodySize") == FeatureStatus_Available
        && GetFeatureStatus(FeatureType_Native, "SteamWorks_GetHTTPResponseBodyData") == FeatureStatus_Available
    );
}

void ScheduleGitHubUpdateCheck()
{
    if (!g_cvUpdateCheck.BoolValue || !g_bHasSteamWorksHTTP)
    {
        return;
    }

    // Check at most once every 6 hours to respect GitHub API rate limits
    int now = GetTime();
    if (g_iLastUpdateCheckTime > 0 && (now - g_iLastUpdateCheckTime) < 21600)
    {
        return;
    }
    g_iLastUpdateCheckTime = now;

    CreateTimer(5.0, Timer_RunGitHubUpdateCheck, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_RunGitHubUpdateCheck(Handle timer)
{
    if (!g_cvUpdateCheck.BoolValue || !g_bHasSteamWorksHTTP)
    {
        return Plugin_Stop;
    }

    Handle req = SteamWorks_CreateHTTPRequest(L4M_SW_HTTP_GET, L4M_UPDATE_API_URL);
    if (req == null)
    {
        return Plugin_Stop;
    }

    SteamWorks_SetHTTPRequestUserAgentInfo(req, "Left4Mutiny-UpdateChecker");
    SteamWorks_SetHTTPRequestHeaderValue(req, "Accept", "application/vnd.github+json");
    SteamWorks_SetHTTPCallbacks(req, OnUpdateHTTPComplete);
    if (!SteamWorks_SendHTTPRequest(req))
    {
        delete req;
    }
    return Plugin_Stop;
}

public void OnUpdateHTTPComplete(Handle hRequest, bool bFailure, bool bRequestSuccessful, int eStatusCode)
{
    if (bFailure || !bRequestSuccessful || eStatusCode != L4M_SW_HTTP_200_OK)
    {
        delete hRequest;
        return;
    }

    int bodySize = 0;
    if (!SteamWorks_GetHTTPResponseBodySize(hRequest, bodySize) || bodySize <= 0 || bodySize > 131072)
    {
        delete hRequest;
        return;
    }

    char[] body = new char[bodySize + 1];
    if (!SteamWorks_GetHTTPResponseBodyData(hRequest, body, bodySize))
    {
        delete hRequest;
        return;
    }
    delete hRequest;

    char remoteTag[32];
    if (!ExtractJsonStringField(body, "tag_name", remoteTag, sizeof(remoteTag)))
    {
        return;
    }

    if (CompareSemVer(remoteTag, L4D2_MUTINY_VERSION) > 0)
    {
        g_bUpdateAvailable = true;
        strcopy(g_sLatestVersionTag, sizeof(g_sLatestVersionTag), remoteTag);
        LogMessage("[Left4Mutiny] New version available: %s (current: %s) -> %s",
            g_sLatestVersionTag, L4D2_MUTINY_VERSION, L4M_RELEASE_PAGE_URL);
    }
    else
    {
        g_bUpdateAvailable = false;
        g_sLatestVersionTag[0] = '\0';
    }
}

void NotifyAdminIfUpdateAvailable(int client)
{
    if (!g_cvUpdateCheck.BoolValue || !g_bUpdateAvailable || g_sLatestVersionTag[0] == '\0')
    {
        return;
    }
    if (!CheckCommandAccess(client, "sm_mutiny_toggle", ADMFLAG_CONFIG))
    {
        return;
    }
    Mutiny_PrintToChatTag(client, "%t", "Core_UpdateAvailable", g_sLatestVersionTag, L4D2_MUTINY_VERSION, L4M_RELEASE_PAGE_URL);
}

bool ExtractJsonStringField(const char[] json, const char[] key, char[] out, int maxlen)
{
    char pattern[64];
    FormatEx(pattern, sizeof(pattern), "\"%s\"", key);
    int pos = StrContains(json, pattern, true);
    if (pos == -1) return false;

    pos += strlen(pattern);
    while (json[pos] == ' ' || json[pos] == '\t' || json[pos] == '\r' || json[pos] == '\n') pos++;
    if (json[pos] != ':') return false;
    pos++;
    while (json[pos] == ' ' || json[pos] == '\t' || json[pos] == '\r' || json[pos] == '\n') pos++;
    if (json[pos] != '"') return false;
    pos++;

    int w = 0;
    while (json[pos] != '\0' && json[pos] != '"' && w < maxlen - 1)
    {
        out[w++] = json[pos++];
    }
    out[w] = '\0';
    return (w > 0);
}

void ParseSemVer(const char[] raw, int &major, int &minor, int &patch, bool &isPre, char[] preTag, int preMaxlen)
{
    int start = 0;
    if (raw[0] == 'v' || raw[0] == 'V') start = 1;

    char work[48];
    strcopy(work, sizeof(work), raw[start]);

    int dash = FindCharInString(work, '-');
    if (dash != -1)
    {
        isPre = true;
        strcopy(preTag, preMaxlen, work[dash + 1]);
        work[dash] = '\0';
    }
    else
    {
        isPre = false;
        preTag[0] = '\0';
    }

    char parts[3][16];
    int n = ExplodeString(work, ".", parts, 3, sizeof(parts[]));
    major = (n >= 1) ? StringToInt(parts[0]) : 0;
    minor = (n >= 2) ? StringToInt(parts[1]) : 0;
    patch = (n >= 3) ? StringToInt(parts[2]) : 0;
}

int CompareSemVer(const char[] a, const char[] b)
{
    int aMaj, aMin, aPat, bMaj, bMin, bPat;
    bool aPre, bPre;
    char aPreTag[24], bPreTag[24];
    ParseSemVer(a, aMaj, aMin, aPat, aPre, aPreTag, sizeof(aPreTag));
    ParseSemVer(b, bMaj, bMin, bPat, bPre, bPreTag, sizeof(bPreTag));

    if (aMaj != bMaj) return (aMaj > bMaj) ? 1 : -1;
    if (aMin != bMin) return (aMin > bMin) ? 1 : -1;
    if (aPat != bPat) return (aPat > bPat) ? 1 : -1;

    // Release > Pre-release for same numeric version (e.g. 1.0.0 > 1.0.0-pre)
    if (!aPre && bPre) return 1;
    if (aPre && !bPre) return -1;
    if (aPre && bPre) return strcmp(aPreTag, bPreTag, false);
    return 0;
}
