// Checks the API for other plugins. Starts after resetscore_modes.sma
#include <amxmodx>
#include <fakemeta>
#include <reapi>
#include <resetscore>

#pragma semicolon 1

new bool:g_bCancel;
new g_iPre, g_iPost, g_iAdmin, g_iFrags, g_iDeaths;
new bool:g_bErrorExpected, g_iError, g_szError[128];

public plugin_init()
{
	register_plugin("Reset Score API Test", "1.0.0", "belomaxorka");

	new szMap[32];
	get_mapname(szMap, charsmax(szMap));

	if (equal(szMap, "de_aztec"))
	{
		set_error_filter("OnError");
		set_task(3.0, "RunTests");
	}
}

// Keeps the errors that the test causes on purpose out of the log. Any other error still gets there and fails the run
public OnError(const iError, const bool:bDebug, const szMessage[])
{
	if (!g_bErrorExpected)
	{
		return PLUGIN_CONTINUE;
	}

	g_iError = iError;
	copy(g_szError, charsmax(g_szError), szMessage);
	return PLUGIN_HANDLED;
}

public rs_reset_pre(const id, const iAdmin)
{
	g_iPre++;
	return g_bCancel ? PLUGIN_HANDLED : PLUGIN_CONTINUE;
}

public rs_reset_post(const id, const iAdmin, const iFrags, const iDeaths)
{
	g_iPost++;
	g_iAdmin = iAdmin;
	g_iFrags = iFrags;
	g_iDeaths = iDeaths;
}

public RunTests()
{
	new id = CreateBot("First");
	new iAdmin = CreateBot("Admin");

	SetScore(id, 7, 5);
	Check(rs_reset_player(id, iAdmin), "native resets the score");
	Check(IsScore(id, 0, 0), "score is zero");
	Check(g_iPre == 1 && g_iPost == 1, "each forward is called once");
	Check(g_iAdmin == iAdmin && g_iFrags == 7 && g_iDeaths == 5, "forward gets the admin and the old score");

	Check(!rs_reset_player(id), "nothing to reset: native returns false");
	Check(g_iPre == 1 && g_iPost == 1, "nothing to reset: no forwards");

	SetScore(id, -2, 3);
	g_bCancel = true;
	Check(!rs_reset_player(id), "cancelled: native returns false");
	Check(IsScore(id, -2, 3) && g_iPost == 1, "cancelled: score is kept, no post forward");

	amxclient_cmd(id, "rs");
	Check(IsScore(id, -2, 3), "cancelled: own command is cancelled too");

	g_bCancel = false;
	amxclient_cmd(id, "rs");
	Check(IsScore(id, 0, 0) && g_iAdmin == 0 && g_iFrags == -2, "own command: cancelled try starts no cooldown, admin is 0");

	SetScore(id, 1, 1);
	Check(rs_reset_player(id), "native ignores the cooldown");

	SetScore(id, 4, 4);
	server_cmd("opt_reset %d", get_user_userid(id));
	server_exec();
	Check(IsScore(id, 0, 0) && g_iFrags == 4, "optional dependency works");

	// An error stops the function that has caused it, so every call has its own task
	set_task(0.1, "CallForNobody", 0);
}

public CallForNobody(const id)
{
	g_iPre = g_iPost = g_iError = 0;
	g_szError[0] = EOS;
	g_bErrorExpected = true;
	set_task(0.1, "CheckError", id);
	rs_reset_player(id);

	// Never gets here if the native does what resetscore.inc says
	g_bErrorExpected = false;
}

public CheckError(const id)
{
	Check(g_bErrorExpected && g_iError == AMX_ERR_NATIVE && contain(g_szError, "not connected") != -1, fmt("player %d is not connected: native is an error", id));
	Check(!g_iPre && !g_iPost, fmt("player %d is not connected: no forwards", id));
	g_bErrorExpected = false;

	// The console, then a free slot, then a number that no player can have
	if (id <= MaxClients)
	{
		set_task(0.1, "CallForNobody", id ? MaxClients + 1 : MaxClients);
		return;
	}

	// Goes on in resetscore_admin.sma
	server_cmd("changelevel de_inferno");
}

CreateBot(const szName[])
{
	new szReject[128];
	new id = engfunc(EngFunc_CreateFakeClient, szName);
	dllfunc(DLLFunc_ClientConnect, id, szName, "127.0.0.1", szReject);
	dllfunc(DLLFunc_ClientPutInServer, id);
	rg_join_team(id, TEAM_CT);
	return id;
}

SetScore(const id, const iFrags, const iDeaths)
{
	set_entvar(id, var_frags, float(iFrags));
	set_member(id, m_iDeaths, iDeaths);
}

bool:IsScore(const id, const iFrags, const iDeaths)
{
	return floatround(Float:get_entvar(id, var_frags)) == iFrags && get_member(id, m_iDeaths) == iDeaths;
}

Check(const bool:bPassed, const szName[])
{
	Write("%s API: %s", bPassed ? "PASS" : "FAIL", szName);
}

Write(const szFormat[], any:...)
{
	new szText[192];
	vformat(szText, charsmax(szText), szFormat, 2);
	write_file("test_results.txt", szText);
}
