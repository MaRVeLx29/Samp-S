#if defined _inc_youtube_sistemi
	#endinput
#endif
#define _inc_youtube_sistemi

#include <a_samp>
#include <sscanf2>
#include <mysql>

// ... (Diğer include'larınız ve tanımlamalarınız buraya gelecek)

#define 	YOUTUBE_KANAL_LEVEL     5
#define 	YOUTUBE_VIDEO_UCRET     50
#define 	MAX_YOUTUBE_KANAL_ADI	20
#define 	MAX_YOUTUBE_VIDEO_ADI	20

// ... (Mevcut YouTube sisteminizin geri kalanı)

// YENİ EKLENEN KOMUTLAR VE FONKSİYONLAR

CMD:begen(playerid, params[])
{
    new videoadi[MAX_YOUTUBE_VIDEO_ADI];
    if (sscanf(params, "s[20]", videoadi))
    {
        SendClientMessage(playerid, -1, "{FF0000}Kullanım: /begen [video adı]");
        return 1;
    }

    new sorgu[256];
    mysql_format(g_SQL, sorgu, sizeof(sorgu), "SELECT yvid FROM youtubevideo WHERE videoadi = '%e' LIMIT 1", videoadi);
    mysql_tquery(g_SQL, sorgu, "VideoVarMiKontrol", "dds", playerid, 1, videoadi); // 1 = begeni

    return 1;
}

CMD:begenme(playerid, params[])
{
    new videoadi[MAX_YOUTUBE_VIDEO_ADI];
    if (sscanf(params, "s[20]", videoadi))
    {
        SendClientMessage(playerid, -1, "{FF0000}Kullanım: /begenme [video adı]");
        return 1;
    }

    new sorgu[256];
    mysql_format(g_SQL, sorgu, sizeof(sorgu), "SELECT yvid FROM youtubevideo WHERE videoadi = '%e' LIMIT 1", videoadi);
    mysql_tquery(g_SQL, sorgu, "VideoVarMiKontrol", "dds", playerid, 0, videoadi); // 0 = begenme

    return 1;
}

forward VideoVarMiKontrol(playerid, oyturu, videoadi[]);
public VideoVarMiKontrol(playerid, oyturu, videoadi[])
{
    if (!cache_num_rows())
    {
        HataMesajGonder(playerid, "{FF0000}Youtube'da '%s' adında bir video bulunamadı.", videoadi);
        return 1;
    }

    new video_yvid;
    cache_get_value_int(0, "yvid", video_yvid);

    new sorgu[256];
    mysql_format(g_SQL, sorgu, sizeof(sorgu), "SELECT id FROM youtube_oylamalar WHERE oyuncu = '%e' AND video_yvid = %d", YoutubeOyuncuAd(playerid), video_yvid);
    mysql_tquery(g_SQL, sorgu, "OyKontrol", "ddds", playerid, oyturu, video_yvid, videoadi);

    return 1;
}

forward OyKontrol(playerid, oyturu, video_yvid, videoadi[]);
public OyKontrol(playerid, oyturu, video_yvid, videoadi[])
{
    if (cache_num_rows())
    {
        HataMesajGonder(playerid, "{FF0000}Bu videoya zaten oy verdiniz.");
        return 1;
    }

    new sorgu[300];
    if(oyturu == 1) // Beğeni
    {
        mysql_format(g_SQL, sorgu, sizeof(sorgu), "UPDATE youtubevideo SET begeni = begeni + 1 WHERE yvid = %d", video_yvid);
        BilgiMesajGonder(playerid, "{05A533}'%s' videosunu beğendiniz!", videoadi);
    }
    else // Beğenmeme
    {
        mysql_format(g_SQL, sorgu, sizeof(sorgu), "UPDATE youtubevideo SET dislike = dislike + 1 WHERE yvid = %d", video_yvid);
        BilgiMesajGonder(playerid, "{FF0000}'%s' videosunu beğenmediniz!", videoadi);
    }
    mysql_tquery(g_SQL, sorgu, "", "");

    // Oyuncunun oy verdiğini kaydet
    mysql_format(g_SQL, sorgu, sizeof(sorgu), "INSERT INTO youtube_oylamalar (oyuncu, video_yvid) VALUES ('%e', %d)", YoutubeOyuncuAd(playerid), video_yvid);
    mysql_tquery(g_SQL, sorgu, "", "");

    return 1;
}