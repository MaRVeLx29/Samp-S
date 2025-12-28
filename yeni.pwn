#include <a_samp>
#include <a_mysql>
#include <sscanf2>

// ============ MySQL Ayarlarý ============
#define MYSQL_HOST "localhost"
#define MYSQL_USER "root"
#define MYSQL_PASS ""
#define MYSQL_DB   "roleplay"

// ============ Dialog ID'leri ============
#define D_LOGIN         1000
#define D_REGISTER      1001
#define D_AGE           1002
#define D_SKINTONE      1003
#define D_RACE          1004
#define D_REFERRER_ASK  1005
#define D_REFERRER_INP  1006
#define D_RULES         1007

// ============ Player Data ============
enum E_PLAYER
{
    bool:Loaded,
    SQL_ID,

    PassHash[65],
    bool:Registered,

    Age,
    SkinTone,
    Race,
    Referrer[24],

    Token,

    Float:PosX,
    Float:PosY,
    Float:PosZ,
    Float:PosA,

    Cash,
    Float:Armor,
    Float:HP,

    Level,
    Kills,
    Deaths
};
new P[MAX_PLAYERS][E_PLAYER];

new MySQL:g_SQL;

// Basit hash örneði (demo). Prod’da daha iyi hash kullanýrýz.
// Þimdilik: SHA256 pluginin yoksa bile akýþ otursun diye "fake" hash yapmýyoruz.
// En iyi seçenek: bcrypt/argon2 yoksa en azýndan Whirlpool (WP_Hash) + salt.
stock HashPassword(const input[], output[], outLen)
{
    // DEMO: gerçek sistemde hash þart!
    // Þimdilik direkt kopyalýyor gibi davranmayalým: küçük bir "obfuscate"
    // Not: Bu güvenli deðil. Sonraki adýmda gerçek hash ekleyeceðiz.
    format(output, outLen, "h_%s_42", input);
}

// Ýsim güvenliði (SQL injection önlemek için)
stock EscapeName(const in[], out[], outLen)
{
    mysql_escape_string(in, out, outLen);
    return 1;
}

public OnGameModeInit()
{
    g_SQL = mysql_connect(MYSQL_HOST, MYSQL_USER, MYSQL_PASS, MYSQL_DB);
    if (g_SQL == MYSQL_INVALID_HANDLE)
    {
        print("[MYSQL] Baglanti basarisiz!");
        SendRconCommand("exit");
        return 1;
    }
    print("[MYSQL] Baglandi.");

    return 1;
}

public OnGameModeExit()
{
    mysql_close(g_SQL);
    return 1;
}

public OnPlayerConnect(playerid)
{
    // Sýfýrla
    P[playerid][Loaded] = false;
    P[playerid][Registered] = false;
    P[playerid][SQL_ID] = 0;
    P[playerid][Age] = 0;
    P[playerid][SkinTone] = 0;
    P[playerid][Race] = 0;
    P[playerid][Token] = 0;

    format(P[playerid][Referrer], 24, "");

    // Oyuncuyu “bekleme odasý” gibi bir yere al (görsel güvenlik)
    SetPlayerPos(playerid, 1958.3783, 1343.1572, 15.3746);
    SetPlayerFacingAngle(playerid, 270.0);
    TogglePlayerControllable(playerid, 0);

    LoadOrCreateAccount(playerid);
    return 1;
}

stock LoadOrCreateAccount(playerid)
{
    new name[MAX_PLAYER_NAME], esc[64];
    GetPlayerName(playerid, name, sizeof name);
    EscapeName(name, esc, sizeof esc);

    new q[256];
    format(q, sizeof q, "SELECT * FROM players WHERE name='%s' LIMIT 1", esc);
    mysql_tquery(g_SQL, q, "OnAccountCheck", "d", playerid);
    return 1;
}

forward OnAccountCheck(playerid);
public OnAccountCheck(playerid)
{
    if(!IsPlayerConnected(playerid)) return 1;

    if (cache_num_rows() > 0)
    {
        // Kayýt var › login
        cache_get_value_int(0, "id", P[playerid][SQL_ID]);
        cache_get_value(0, "pass_hash", P[playerid][PassHash], 65);
        cache_get_value_int(0, "registered", P[playerid][Registered]);

        // Diðer verileri de çek
        cache_get_value_int(0, "age", P[playerid][Age]);
        cache_get_value_int(0, "skin_tone", P[playerid][SkinTone]);
        cache_get_value_int(0, "race", P[playerid][Race]);
        cache_get_value(0, "referrer", P[playerid][Referrer], 24);

        cache_get_value_int(0, "token", P[playerid][Token]);

        cache_get_value_float(0, "pos_x", P[playerid][PosX]);
        cache_get_value_float(0, "pos_y", P[playerid][PosY]);
        cache_get_value_float(0, "pos_z", P[playerid][PosZ]);
        cache_get_value_float(0, "pos_a", P[playerid][PosA]);

        cache_get_value_int(0, "cash", P[playerid][Cash]);
        cache_get_value_float(0, "armor", P[playerid][Armor]);
        cache_get_value_float(0, "hp", P[playerid][HP]);

        cache_get_value_int(0, "level", P[playerid][Level]);
        cache_get_value_int(0, "kills", P[playerid][Kills]);
        cache_get_value_int(0, "deaths", P[playerid][Deaths]);

        P[playerid][Loaded] = true;

        ShowPlayerDialog(playerid, D_LOGIN, DIALOG_STYLE_PASSWORD,
            "Giris Yap",
            "{FFFFFF}Sifreyi gir:",
            "Giris", "Cikis");
    }
    else
    {
        // Kayýt yok › register
        ShowPlayerDialog(playerid, D_REGISTER, DIALOG_STYLE_PASSWORD,
            "Kayit Ol",
            "{FFFFFF}Yeni sifre belirle:",
            "Kayit", "Cikis");
    }
    return 1;
}

public OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if(!IsPlayerConnected(playerid)) return 0;

    switch(dialogid)
    {
        case D_REGISTER:
        {
            if(!response) return Kick(playerid);

            if(strlen(inputtext) < 4 || strlen(inputtext) > 32)
            {
                ShowPlayerDialog(playerid, D_REGISTER, DIALOG_STYLE_PASSWORD,
                    "Kayit Ol",
                    "{FF6B6B}Sifre 4-32 karakter olmali.\n{FFFFFF}Yeni sifre belirle:",
                    "Kayit", "Cikis");
                return 1;
            }

            new name[MAX_PLAYER_NAME], esc[64];
            GetPlayerName(playerid, name, sizeof name);
            EscapeName(name, esc, sizeof esc);

            new hash[65];
            HashPassword(inputtext, hash, sizeof hash);

            new q[512];
			format(q, sizeof(q), "INSERT INTO players (name, pass_hash, registered, cash, hp, armor, level, last_login) VALUES('%s','%s',1,500,100,0,1,%d)", esc, hash, gettime());


            mysql_tquery(g_SQL, q, "OnRegistered", "ds", playerid, hash);
            return 1;
        }

        case D_LOGIN:
        {
            if(!response) return Kick(playerid);

            new hash[65];
            HashPassword(inputtext, hash, sizeof hash);

            if(strcmp(hash, P[playerid][PassHash], true) != 0)
            {
                ShowPlayerDialog(playerid, D_LOGIN, DIALOG_STYLE_PASSWORD,
                    "Giris Yap",
                    "{FF6B6B}Sifre yanlis.\n{FFFFFF}Tekrar dene:",
                    "Giris", "Cikis");
                return 1;
            }

            // Login OK
            TogglePlayerControllable(playerid, 1);

            // Eðer karakter oluþturma bitmemiþse zincire sok
            if(P[playerid][Age] < 18 || P[playerid][Age] > 60 || P[playerid][SkinTone] == 0 || P[playerid][Race] == 0)
            {
                AskAge(playerid);
            }
            else
            {
                SpawnAndRules(playerid);
            }
            return 1;
        }

        case D_AGE:
        {
            if(!response) return AskAge(playerid);

            new age;
            if(sscanf(inputtext, "d", age))
            {
                ShowPlayerDialog(playerid, D_AGE, DIALOG_STYLE_INPUT,
                    "Yas",
                    "{FF6B6B}Sadece sayi gir.\n{FFFFFF}Yasin kac? (18-60)",
                    "Onayla", "Geri");
                return 1;
            }
            if(age < 18 || age > 60)
            {
                ShowPlayerDialog(playerid, D_AGE, DIALOG_STYLE_INPUT,
                    "Yas",
                    "{FF6B6B}Yas 18-60 arasi olmali.\n{FFFFFF}Yasin kac? (18-60)",
                    "Onayla", "Geri");
                return 1;
            }

            P[playerid][Age] = age;
            SaveFieldInt(playerid, "age", age);

            AskSkinTone(playerid);
            return 1;
        }

        case D_SKINTONE:
        {
            if(!response) return AskSkinTone(playerid);

            // listitem: 0=beyaz, 1=siyah
            P[playerid][SkinTone] = (listitem == 0) ? 1 : 2;
            SaveFieldInt(playerid, "skin_tone", P[playerid][SkinTone]);

            AskRace(playerid);
            return 1;
        }

        case D_RACE:
        {
            if(!response) return AskRace(playerid);

            // Örnek preset: 1-3
            P[playerid][Race] = listitem + 1;
            SaveFieldInt(playerid, "race", P[playerid][Race]);

            AskReferrer(playerid);
            return 1;
        }

        case D_REFERRER_ASK:
        {
            if(!response)
            {
                // Hayýr
                format(P[playerid][Referrer], 24, "");
                SaveFieldString(playerid, "referrer", "");
                SpawnAndRules(playerid);
                return 1;
            }

            // Evet › isim al
            ShowPlayerDialog(playerid, D_REFERRER_INP, DIALOG_STYLE_INPUT,
                "Oneren Oyuncu",
                "{FFFFFF}Oneren oyuncunun adini yaz:\n{A9A9A9}(Bos birakmak icin Cancel kullanma, Hayir de.)",
                "Kaydet", "Geri");
            return 1;
        }

        case D_REFERRER_INP:
        {
            if(!response) return AskReferrer(playerid);

            if(strlen(inputtext) < 3 || strlen(inputtext) > 24)
            {
                ShowPlayerDialog(playerid, D_REFERRER_INP, DIALOG_STYLE_INPUT,
                    "Oneren Oyuncu",
                    "{FF6B6B}Isim 3-24 karakter olmali.\n{FFFFFF}Oneren oyuncunun adini yaz:",
                    "Kaydet", "Geri");
                return 1;
            }

            // Kendi adýný yazmasýn
            new myName[MAX_PLAYER_NAME];
            GetPlayerName(playerid, myName, sizeof myName);
            if(strcmp(myName, inputtext, true) == 0)
            {
                ShowPlayerDialog(playerid, D_REFERRER_INP, DIALOG_STYLE_INPUT,
                    "Oneren Oyuncu",
                    "{FF6B6B}Kendi adini yazamazsin.\n{FFFFFF}Oneren oyuncunun adini yaz:",
                    "Kaydet", "Geri");
                return 1;
            }

            format(P[playerid][Referrer], 24, "%s", inputtext);
            SaveFieldString(playerid, "referrer", inputtext);

            // Þimdilik sadece kaydettik.
            // Ýleride: referrer’a token ödülü veren sistemi kuracaðýz.

            SpawnAndRules(playerid);
            return 1;
        }

        case D_RULES:
        {
            // 15 saniye kilit: ESC ile kapatmayý da engelle
            new until = GetPVarInt(playerid, "RulesUntil");
            if(GetTickCount() < until)
            {
                ShowRulesDialog(playerid); // tekrar aç
                return 1;
            }

            // Süre doldu › ancak response=1 ile kapanýr
            if(!response)
            {
                ShowRulesDialog(playerid);
                return 1;
            }

            DeletePVar(playerid, "RulesUntil");
            return 1;
        }
    }
    return 0;
}

// ============ Register callback ============
forward OnRegistered(playerid, hash[]);
public OnRegistered(playerid, hash[])
{
    if(!IsPlayerConnected(playerid)) return 1;

    P[playerid][SQL_ID] = cache_insert_id();
    format(P[playerid][PassHash], 65, "%s", hash);
    P[playerid][Registered] = true;
    P[playerid][Loaded] = true;

    TogglePlayerControllable(playerid, 1);

    AskAge(playerid);
    return 1;
}

// ============ Dialog Helper’lar ============
stock AskAge(playerid)
{
    ShowPlayerDialog(playerid, D_AGE, DIALOG_STYLE_INPUT,
        "Yas",
        "{FFFFFF}Yasin kac? (18-60)",
        "Onayla", "Geri");
    return 1;
}

stock AskSkinTone(playerid)
{
    ShowPlayerDialog(playerid, D_SKINTONE, DIALOG_STYLE_LIST,
        "Ten Rengi",
        "Beyaz\nSiyah",
        "Sec", "Geri");
    return 1;
}

stock AskRace(playerid)
{
    // “Irk” yerine istersen “Koken” / “Arkaplan” diye yumuþatabiliriz.
    ShowPlayerDialog(playerid, D_RACE, DIALOG_STYLE_LIST,
        "Irk / Koken",
        "Secenek 1\nSecenek 2\nSecenek 3",
        "Sec", "Geri");
    return 1;
}

stock AskReferrer(playerid)
{
    ShowPlayerDialog(playerid, D_REFERRER_ASK, DIALOG_STYLE_MSGBOX,
        "Oneren Oyuncu",
        "{FFFFFF}Seni sunucuya oneren bir oyuncu var mi?\n{A9A9A9}Varsa ileride ona token kazandiracak.",
        "Evet", "Hayir");
    return 1;
}

// ============ Spawn + Kurallar ============
stock SpawnAndRules(playerid)
{
    // Eðer DB’de daha önce kayýtlý pozisyon yoksa baþlangýç spawný
    if(P[playerid][PosZ] == 0.0)
    {
        P[playerid][PosX] = 1642.4;
        P[playerid][PosY] = -2335.6;
        P[playerid][PosZ] = 13.5;
        P[playerid][PosA] = 90.0;

        SavePosition(playerid, P[playerid][PosX], P[playerid][PosY], P[playerid][PosZ], P[playerid][PosA]);
    }

    SetPlayerPos(playerid, P[playerid][PosX], P[playerid][PosY], P[playerid][PosZ]);
    SetPlayerFacingAngle(playerid, P[playerid][PosA]);

    ResetPlayerMoney(playerid);
    GivePlayerMoney(playerid, P[playerid][Cash]);
    SetPlayerArmour(playerid, P[playerid][Armor]);
    SetPlayerHealth(playerid, P[playerid][HP]);
    SetPlayerScore(playerid, P[playerid][Level]);

    // Burada skin/karakter görünümü de baðlarýz (ten rengi vs. skin seçimi)
    // Þimdilik temel akýþ.

    ShowRulesDialog(playerid);
    return 1;
}

stock ShowRulesDialog(playerid)
{
    if(!GetPVarInt(playerid, "RulesUntil")) SetPVarInt(playerid, "RulesUntil", GetTickCount() + 15000);

    new msg[512];
    format(msg, sizeof(msg), "{FFFFFF}1) RP disi hareket yok.\n2) Hakaret / toxic yok.\n3) Bug abuse yok.\n4) Yetkili kararina saygi.\n\n{A9A9A9}Not: 15 saniye dolmadan kapatamazsin.");

    ShowPlayerDialog(playerid, D_RULES, DIALOG_STYLE_MSGBOX, "Kurallar", msg, "Tamam", "");
    return 1;
}



// ============ DB Save yardýmcýlarý ============
stock SaveFieldInt(playerid, const field[], value)
{
    new q[256];
    format(q, sizeof q, "UPDATE players SET %s=%d WHERE id=%d LIMIT 1", field, value, P[playerid][SQL_ID]);
    mysql_tquery(g_SQL, q);
    return 1;
}

stock SaveFieldString(playerid, const field[], const value[])
{
    new esc[128];
    mysql_escape_string(value, esc, sizeof esc);

    new q[300];
    format(q, sizeof q, "UPDATE players SET %s='%s' WHERE id=%d LIMIT 1", field, esc, P[playerid][SQL_ID]);
    mysql_tquery(g_SQL, q);
    return 1;
}

stock SavePosition(playerid, Float:x, Float:y, Float:z, Float:a)
{
    new q[512];
    format(q, sizeof q,
        "UPDATE players SET pos_x=%f, pos_y=%f, pos_z=%f, pos_a=%f WHERE id=%d LIMIT 1",
        x, y, z, a, P[playerid][SQL_ID]);
    mysql_tquery(g_SQL, q);
    return 1;
}

public OnPlayerDisconnect(playerid, reason)
{
    if(P[playerid][Loaded] && P[playerid][SQL_ID] > 0)
    {
        // Çýkýþta son konum + stat kaydet
        new Float:x, Float:y, Float:z, Float:a;
        GetPlayerPos(playerid, x, y, z);
        GetPlayerFacingAngle(playerid, a);

        new cash = GetPlayerMoney(playerid);
        new Float:hp, Float:ar;
        GetPlayerHealth(playerid, hp);
        GetPlayerArmour(playerid, ar);

        P[playerid][Cash] = cash;
        P[playerid][HP] = hp;
        P[playerid][Armor] = ar;
        P[playerid][Level] = GetPlayerScore(playerid);

        SavePosition(playerid, x, y, z, a);

        new q[512];
        format(q, sizeof q,
            "UPDATE players SET cash=%d, hp=%f, armor=%f, level=%d, last_login=%d WHERE id=%d LIMIT 1",
            P[playerid][Cash], P[playerid][HP], P[playerid][Armor], P[playerid][Level], gettime(), P[playerid][SQL_ID]);
        mysql_tquery(g_SQL, q);
    }
    return 1;
}

