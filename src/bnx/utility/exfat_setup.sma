/*
 * /opt0/bn/script/utility/exfat_setup.bnx: Small 2.1.0, sc -d0 -t0 -\ -C+ -P+ -;+ -iinclude
 * First-boot wizard to create an exFAT partition at the end of the internal HDD.
 * The slider moves right-to-left: far right = 0 GB (no exFAT), left = more exFAT,
 * stopping at the end of the last non-empty APA partition.
 */

#include <core>
#include <bn>
#include <float>

#pragma dynamic 2048

#include "tag.inc"
#include "xmlsync.inc"
#include "disc.inc"
#include "background.inc"
#include "bgmode.inc"
#include "focus.inc"
#include "misc.inc"
#include "dom.inc"

const Float:WIN_W = 540.0;
const Float:WIN_H = 340.0;
const Float:BAR_W = 440.0;
const Float:BAR_Y = 26.0;

new g_common_bg_name[] = "SCEI:CommonBG";
new g_focus;
new g_win_root;
new g_title;
new g_desc1;
new g_desc2;
new g_lbl_exfat;
new g_lbl_apa;
new g_lbl_disk;
new g_lbl_apa_mark;
new g_lbl_hint;
new g_bar_track;
new g_bar_apa;
new g_bar_exfat;
new g_apa_tick;
new g_thumb;

new g_total_mb;
new g_apa_mb;
new g_max_gb;
new g_exfat_gb;
new g_disk_gb;

get_text(id[], dest[], maxlen)
{
    dest[0] = 0;
    new node = domFindTag(domRoot(), "TEXT", id, 0);
    if (node)
    {
        domGetData(node, "value", dest, maxlen);
    }
}

load_common_bg(link_id[], Float:fade_time)
{
    new name[256];
    if (wndGetName(WND_BG, name, 256) && 0 == strcmp(name, g_common_bg_name))
    {
        return;
    }
    new url[256];
    new node = domFindTag(domRoot(), "LINK", link_id, 0);
    if (node)
    {
        domGetData(node, "href", url, 256);
        xmlMakeFullPath(url, 256);
    }
    xmlLoadStart(url, g_common_bg_name, _, XMLLOAD_BG);
    wait_xml_load();
    fade_in_background(fade_time);
}

ask_yes_no(msg[], yes[], no[], select)
{
    new args[256];
    sprintf(args, "msg=%s;yes=%s;no=%s", msg, yes, no);
    new dialog = CreateNull(Disp2D(0));
    SetPos(dialog, 320.0, 224.0, 0.0, 0);
    AttachScript(dialog, _, "confirm_yesno", args);
    SetPubVar(dialog, "manager", Self());
    SetPubVar(dialog, "focus", g_focus);
    SetPubVar(dialog, "select", select);
    while (SCRIPT_FINISHED != ScriptState(dialog))
    {
        sleep;
    }
    new answer = GetPubVar(dialog, "select");
    Destroy(dialog);
    return answer;
}

show_ok(msg[], ok[])
{
    new args[256];
    sprintf(args, "msg=%s;ok=%s", msg, ok);
    new dialog = CreateNull(Disp2D(0));
    SetPos(dialog, 320.0, 224.0, 0.0, 0);
    AttachScript(dialog, _, "confirm_ok", args);
    SetPubVar(dialog, "manager", Self());
    SetPubVar(dialog, "focus", g_focus);
    SetPubVar(dialog, "padhelp", PADHELP_CIRCLE);
    while (SCRIPT_FINISHED != ScriptState(dialog))
    {
        sleep;
    }
    Destroy(dialog);
}

make_label(parent, Float:x, Float:y, size, align, Float:r, Float:g, Float:b)
{
    new lbl = CreateLabel(parent);
    SetPos(lbl, x, y, 0.0, 0);
    SetColor(lbl, r, g, b, 1.0);
    SetOptionI(lbl, TAG("FSIZ"), size);
    SetOptionI(lbl, TAG("HALN"), align);
    SetOptionI(lbl, TAG("VALN"), ALIGN_CENTER);
    SetOptionI(lbl, TAG("ALPH"), BLEND_ADD);
    SetOptionI(lbl, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(lbl, TAG("ZOFS"), 2.0);
    return lbl;
}

init_ui()
{
    g_win_root = CreateNull(Disp2D(0));
    SetPos(g_win_root, 320.0, 224.0, 0.0, 0);

    new defocus = CreateDefocus(g_win_root);
    SetColor(defocus, 0.35, 0.35, 0.35, 1.0);
    SetOptionI(defocus, TAG("LEVL"), 3);
    SetOptionI(defocus, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(defocus, TAG("ZOFS"), -3.0);

    new win = CreatePlane3x3(defocus);
    SetScale(win, WIN_W, WIN_H, 1.0);
    SetColor(win, 0.0, 0.2353, 0.3922, 1.0);
    SetTexture(win, imgGetResource(RES_WINDOW1), 0, -1);
    SetOptionI(win, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(win, TAG("ZOFS"), -1.0);
    SetOptionI(win, TAG("ALPH"), BLEND_ADD);
    {
        new Float:tex_m[4] = {0.5, 0.5, 0.5, 0.5};
        new Float:m[4];
        m[0] = m[1] = 0.5 * 128.0 / WIN_W;
        m[2] = m[3] = 0.5 * 128.0 / WIN_H;
        SetOptionP(win, TAG("MGNT"), tex_m, 4);
        SetOptionP(win, TAG("MGN"), m, 4);
    }

    new text[128];
    get_text("exfat_title", text, sizeof text);
    g_title = make_label(defocus, 0.0, -130.0, 20, ALIGN_CENTER, 0.9, 0.95, 1.0);
    SetOptionS(g_title, TAG("UTF8"), text);

    get_text("exfat_desc1", text, sizeof text);
    g_desc1 = make_label(defocus, 0.0, -98.0, 14, ALIGN_CENTER, 0.78, 0.85, 0.95);
    SetOptionS(g_desc1, TAG("UTF8"), text);

    get_text("exfat_desc2", text, sizeof text);
    g_desc2 = make_label(defocus, 0.0, -78.0, 14, ALIGN_CENTER, 0.78, 0.85, 0.95);
    SetOptionS(g_desc2, TAG("UTF8"), text);

    g_lbl_exfat = make_label(defocus, 0.0, -32.0, 20, ALIGN_CENTER, 0.35, 0.95, 0.65);
    g_lbl_apa = make_label(defocus, -0.5 * BAR_W, 84.0, 14, ALIGN_LEFT, 0.78, 0.85, 0.95);
    g_lbl_disk = make_label(defocus, 0.5 * BAR_W, 84.0, 14, ALIGN_RIGHT, 0.78, 0.85, 0.95);
    g_lbl_apa_mark = make_label(defocus, -0.5 * BAR_W, 54.0, 12, ALIGN_LEFT, 0.95, 0.75, 0.35);

    get_text("exfat_hint", text, sizeof text);
    g_lbl_hint = make_label(defocus, 0.0, 128.0, 14, ALIGN_CENTER, 0.75, 0.88, 1.0);
    SetOptionS(g_lbl_hint, TAG("UTF8"), text);

    g_bar_track = CreatePlane3x3(defocus);
    SetPos(g_bar_track, 0.0, BAR_Y, 0.0, 0);
    SetScale(g_bar_track, BAR_W, 14.0, 1.0);
    SetColor(g_bar_track, 0.6, 0.7, 0.85, 0.7);
    SetTexture(g_bar_track, imgGetResource(RES_BAR1), 0, -1);
    SetOptionI(g_bar_track, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionI(g_bar_track, TAG("ALPH"), BLEND_ADD);
    {
        new Float:tm[4] = {0.5, 0.5, 0.5, 0.5};
        new Float:mm[4] = {0.1, 0.1, 0.5, 0.5};
        SetOptionP(g_bar_track, TAG("MGNT"), tm, 4);
        SetOptionP(g_bar_track, TAG("MGN"), mm, 4);
    }

    g_bar_apa = CreatePlane(defocus);
    SetColor(g_bar_apa, 0.25, 0.55, 0.95, 0.85);
    SetOptionI(g_bar_apa, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(g_bar_apa, TAG("ZOFS"), 0.5);
    SetOptionI(g_bar_apa, TAG("ALPH"), BLEND_ADD);

    g_bar_exfat = CreatePlane(defocus);
    SetColor(g_bar_exfat, 0.25, 0.95, 0.55, 0.9);
    SetOptionI(g_bar_exfat, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(g_bar_exfat, TAG("ZOFS"), 0.8);
    SetOptionI(g_bar_exfat, TAG("ALPH"), BLEND_ADD);

    g_apa_tick = CreatePlane(defocus);
    SetColor(g_apa_tick, 1.0, 0.75, 0.25, 0.95);
    SetOptionI(g_apa_tick, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(g_apa_tick, TAG("ZOFS"), 1.0);
    SetOptionI(g_apa_tick, TAG("ALPH"), BLEND_ADD);

    g_thumb = CreatePlane(defocus);
    SetScale(g_thumb, 8.0, 28.0, 1.0);
    SetColor(g_thumb, 1.0, 1.0, 1.0, 1.0);
    SetOptionI(g_thumb, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(g_thumb, TAG("ZOFS"), 1.5);
    SetOptionI(g_thumb, TAG("ALPH"), BLEND_ADD);

    send_focus(g_focus, g_thumb, 0, 0.5, 16.0, 16.0, 100.0, 1, 1);
}

update_ui()
{
    new Float:apa_frac = float(g_apa_mb) / float(g_total_mb);
    if (apa_frac < 0.0)
        apa_frac = 0.0;
    if (apa_frac > 1.0)
        apa_frac = 1.0;

    new Float:apa_w = BAR_W * apa_frac;
    if (apa_w < 2.0)
        apa_w = 2.0;
    SetPos(g_bar_apa, -0.5 * BAR_W + 0.5 * apa_w, BAR_Y, 0.0, 0);
    SetScale(g_bar_apa, apa_w, 10.0, 1.0);

    new Float:tick_x = -0.5 * BAR_W + apa_w;
    SetPos(g_apa_tick, tick_x, BAR_Y, 0.0, 0);
    SetScale(g_apa_tick, 2.0, 24.0, 1.0);

    new Float:exfat_frac = float(g_exfat_gb) / float(g_disk_gb);
    if (exfat_frac < 0.0)
        exfat_frac = 0.0;
    if (exfat_frac > 1.0 - apa_frac)
        exfat_frac = 1.0 - apa_frac;

    new Float:exfat_w = BAR_W * exfat_frac;
    if (g_exfat_gb <= 0)
    {
        exfat_w = 0.0;
        Hide(g_bar_exfat);
    }
    else
    {
        Show(g_bar_exfat);
        SetPos(g_bar_exfat, 0.5 * BAR_W - 0.5 * exfat_w, BAR_Y, 0.0, 0);
        SetScale(g_bar_exfat, exfat_w, 10.0, 1.0);
    }

    new Float:thumb_x = 0.5 * BAR_W - exfat_w;
    SetPos(g_thumb, thumb_x, BAR_Y, 0.0, 0);

    new fmt[96];
    new line[128];
    if (g_exfat_gb <= 0)
    {
        get_text("exfat_none", line, sizeof line);
    }
    else
    {
        get_text("exfat_size", fmt, sizeof fmt);
        sprintf(line, fmt, g_exfat_gb);
    }
    SetOptionS(g_lbl_exfat, TAG("UTF8"), line);

    new apa_whole = g_apa_mb / 1024;
    new apa_tenth = (g_apa_mb % 1024) * 10 / 1024;
    new ps2_gb = g_disk_gb - g_exfat_gb;
    if (ps2_gb < 0)
        ps2_gb = 0;

    get_text("exfat_ps2_info", fmt, sizeof fmt);
    sprintf(line, fmt, ps2_gb, apa_whole, apa_tenth);
    SetOptionS(g_lbl_apa, TAG("UTF8"), line);

    get_text("exfat_disk_info", fmt, sizeof fmt);
    sprintf(line, fmt, g_disk_gb);
    SetOptionS(g_lbl_disk, TAG("UTF8"), line);

    get_text("exfat_apa_end", fmt, sizeof fmt);
    sprintf(line, fmt, apa_whole, apa_tenth);
    SetOptionS(g_lbl_apa_mark, TAG("UTF8"), line);
}

leave_to_init_setup()
{
    SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
    xmlLoadStart("file:/opt0/bn/script/utility/init_setup.xml", _, "mode=ExfatSetup", XMLLOAD_MAIN);
    wait_xml_load();
    Destroy(Self());
}

main()
{
    start_top_page(0);
    load_common_bg("bg", 1000.0);
    set_background_poor(600.0, 0);
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
    SetPos(Camera(0), 0.0, 0.0, 300.0, 0);
    LookAt(Camera(0), Scene(0), 0.0, 0.0, 0.0, 0, 0.0, 0.0, 0.0);

    if (!hddExfatQuery(g_total_mb, g_apa_mb, g_max_gb, g_exfat_gb) || g_total_mb <= 0)
    {
        leave_to_init_setup();
        return;
    }
    g_disk_gb = g_total_mb / 1024;
    if (g_disk_gb < 1)
        g_disk_gb = 1;

    g_focus = create_focus_plane2("focus");
    SetOptionI(g_focus, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(g_focus, TAG("ZOFS"), 1.0);
    init_ui();
    update_ui();
    SetSystemParam(SYS_PADHELP, PADHELP_CIRCLE | PADHELP_CROSS);

    new fps = FrameRate();
    if (fps <= 0)
        fps = 60;
    new hold_frames = 0;
    new se_cooldown = 0;
    new last_dir = 0;

    for (; ; )
    {
        new held;
        new pressed;
        PadState(held, pressed, _, _, -1);

        new dir = 0;
        if (held & PAD_LEFT)
            dir = 1;  /* left moves slider left -> MORE exFAT */
        else if (held & PAD_RIGHT)
            dir = -1; /* right moves slider right -> LESS exFAT */

        new delta = 0;
        if (pressed & PAD_LEFT)
        {
            delta = 1;
            hold_frames = 0;
            last_dir = 1;
        }
        else if (pressed & PAD_RIGHT)
        {
            delta = -1;
            hold_frames = 0;
            last_dir = -1;
        }
        else if (dir != 0 && dir == last_dir)
        {
            hold_frames++;
            new t1 = fps * 35 / 100;  /* 0.35 s */
            new t2 = fps * 80 / 100;  /* 0.80 s */
            new t3 = fps * 160 / 100; /* 1.60 s */
            new t4 = fps * 260 / 100; /* 2.60 s */
            if (hold_frames >= t4)
                delta = dir * 20;
            else if (hold_frames >= t3)
                delta = dir * 5;
            else if (hold_frames >= t2)
                delta = dir;
            else if (hold_frames >= t1 && (hold_frames % 4) == 0)
                delta = dir;
        }
        else
        {
            hold_frames = 0;
            last_dir = 0;
        }

        if (se_cooldown > 0)
            se_cooldown--;

        if (delta != 0)
        {
            new old_gb = g_exfat_gb;
            g_exfat_gb = clamp(g_exfat_gb + delta, 0, g_max_gb);
            if (g_exfat_gb != old_gb)
            {
                update_ui();
                if (se_cooldown == 0)
                {
                    sndSePlay(SE_CURSOR);
                    se_cooldown = 4;
                }
            }
        }

        if (pressed & PAD_CROSS)
        {
            sndSePlay(SE_CANCEL);
            leave_to_init_setup();
            return;
        }

        if (pressed & PAD_CIRCLE)
        {
            new yes_lbl[16];
            new no_lbl[16];
            new ok_lbl[16];
            new msg[256];
            new fmt[256];
            get_text("exfat_yes", yes_lbl, sizeof yes_lbl);
            get_text("exfat_no", no_lbl, sizeof no_lbl);
            get_text("exfat_ok", ok_lbl, sizeof ok_lbl);

            if (g_exfat_gb == 0)
            {
                get_text("exfat_skip_confirm", msg, sizeof msg);
            }
            else
            {
                get_text("exfat_create_confirm", fmt, sizeof fmt);
                sprintf(msg, fmt, g_exfat_gb, g_disk_gb - g_exfat_gb);
            }

            if (ask_yes_no(msg, yes_lbl, no_lbl, 1) == 0)
            {
                if (g_exfat_gb == 0)
                    get_text("exfat_working_skip", msg, sizeof msg);
                else
                    get_text("exfat_working", msg, sizeof msg);
                SetOptionS(g_lbl_exfat, TAG("UTF8"), msg);
                SetOptionS(g_lbl_hint, TAG("UTF8"), "");
                SystemCommand(SYSCMD_BUSY, 1);

                new rc = hddExfatRunStart(g_exfat_gb);
                if (rc == 0)
                {
                    while ((rc = hddExfatSync()) == 0)
                    {
                        sleep;
                    }
                }
                SystemCommand(SYSCMD_BUSY, 0);

                if (rc > 0)
                {
                    if (g_exfat_gb > 0)
                        get_text("exfat_done", msg, sizeof msg);
                    else
                        get_text("exfat_skip_done", msg, sizeof msg);
                    show_ok(msg, ok_lbl);
                    leave_to_init_setup();
                    return;
                }
                else
                {
                    get_text("exfat_error", msg, sizeof msg);
                    show_ok(msg, ok_lbl);
                    get_text("exfat_hint", msg, sizeof msg);
                    SetOptionS(g_lbl_hint, TAG("UTF8"), msg);
                    update_ui();
                    send_focus(g_focus, g_thumb, 0, 0.5, 16.0, 16.0, 100.0, 1, 1);
                }
            }
            else
            {
                send_focus(g_focus, g_thumb, 0, 0.5, 16.0, 16.0, 100.0, 1, 1);
                SetSystemParam(SYS_PADHELP, PADHELP_CIRCLE | PADHELP_CROSS);
            }
        }
        sleep;
    }
}
