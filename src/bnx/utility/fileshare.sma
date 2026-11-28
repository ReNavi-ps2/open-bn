/*
 * /opt0/bn/script/utility/fileshare.bnx: Small 2.1.0, sc -d0 -t0 -\ -C+ -P+ -;+ -iinclude
 * Not from the modules of Sony: the "Network access (FTP)" screen of ReNavi.
 *
 * It talks to the daemon /etc/rc.d/rc.fileshare through the SQLite database
 * /opt1/database/sqlite/fileshare.db:
 *   fs_cmd(id, cmd)  the commands of the screen: start, stop_soft, stop_abort, ack_restart
 *   fs_state(k, v)   the state of the daemon: state, ip, port, user, pass, mounts, clients,
 *                    uploading, active_file, active_bytes, speed_kbs, aborted_files,
 *                    need_restart, error
 * Every label comes from a <TEXT id="..."> element of fileshare.xml.
 */

#include <core>
#include <bn>
#include <float>

#pragma dynamic 4096

#include "tag.inc"

#define BG_Z 0.0
#define POLL_FRAMES 45
#define BUF 256

/* The modes of the screen. */
#define UI_INIT 0
#define UI_RUNNING 1
#define UI_CONFIRM_ABORT 2
#define UI_STOPPING 3
#define UI_DONE 4
#define UI_ERROR 5

new g_mode;
new g_poll;
new bool:g_started_once;
new bool:g_db_ok;
new g_pad_latch;     /* buttons pressed while the script waited for the database */
new bool:g_exiting;

/* The state of fs_state. */
new g_state[32];
new g_ip[32];
new g_port[16];
new g_user[32];
new g_pass[32];
new g_mounts[BUF];
new g_clients[16];
new g_uploading[16];
new g_file[BUF];
new g_bytes[32];
new g_speed[32];
new g_aborted[BUF];
new g_restart[8];
new g_error[32];

new g_status;
new g_url;
new g_cred;
new g_mounts_label;
new g_clients_label;
new g_xfer;
new g_extra;
new g_hint1;
new g_hint2;
new g_confirm_bg;
new g_confirm1;
new g_confirm2;
new g_confirm3;

new g_text[BUF];
new g_text2[BUF];
new g_line[BUF * 2];

/* The text of the TEXT element id into dest (maxlen cells); "" if there is none. */
get_text(id[], dest[], maxlen = sizeof dest)
{
    dest[0] = 0;
    new node = domFindTag(domRoot(), "TEXT", id, 0);
    if (node)
    {
        domGetData(node, "", dest, maxlen);
    }
}

set_label(label, text[])
{
    SetOptionS(label, TAG("UTF8"), text);
}

/* Sets label to the text of the TEXT element id. */
set_label_text(label, id[])
{
    get_text(id, g_text);
    set_label(label, g_text);
}

/* Sets label to the text of the TEXT element id, a space and value. */
set_label_value(label, id[], value[])
{
    get_text(id, g_text);
    sprintf(g_line, "%s %s", g_text, value);
    set_label(label, g_line);
}

bool:str_eq(a[], b[])
{
    return strcmp(a, b) == 0;
}

/* Waits up to 180 frames for the last datOpen or datSQLExec; true if it succeeded.
   A datSQLExec before the open has run replaces the open in the queue of the
   database thread, so datOpen is waited for too. */
bool:wait_db()
{
    new r = 0;
    for (new tries = 0; r == 0 && tries < 180; tries++)
    {
        r = datSync();
        if (r == 0)
        {
            new pressed;
            sleep;
            PadState(_, pressed, _, _, -1);
            g_pad_latch |= pressed;
        }
    }
    return r > 0;
}

bool:open_db()
{
    return datOpen(DAT_DATABASE, "fileshare", DAT_ORDER_MTIME_DESC) >= 0 && wait_db();
}

/* Runs a statement on fileshare.db and waits up to 180 frames for it; true if it succeeded.
   A failed statement (SQLITE_BUSY while rc.fileshare writes) closes the database in bn,
   so it is reopened and the statement is run once more. */
bool:sql_exec(sql[])
{
    if (!g_db_ok)
    {
        return false;
    }
    datSQLExec(sql);
    if (wait_db())
    {
        return true;
    }
    if (!open_db())
    {
        return false;
    }
    datSQLExec(sql);
    return wait_db();
}

send_cmd(cmd[])
{
    new sql[64];
    sprintf(sql, "INSERT INTO fs_cmd(cmd) VALUES('%s');", cmd);
    sql_exec(sql);
}

/* Field 2 of the row into dest. */
read_value(row, dest[], maxlen = sizeof dest)
{
    dest[0] = 0;
    datGetData(row, 2, dest, maxlen);
}

poll_state()
{
    if (!sql_exec("SELECT k, v FROM fs_state;"))
    {
        return;
    }
    new rows = datGetNum();
    new k[32];
    for (new i = 0; i < rows; i++)
    {
        k[0] = 0;
        datGetData(i, 1, k, sizeof k);
        if (str_eq(k, "state"))
            read_value(i, g_state);
        else if (str_eq(k, "ip"))
            read_value(i, g_ip);
        else if (str_eq(k, "port"))
            read_value(i, g_port);
        else if (str_eq(k, "user"))
            read_value(i, g_user);
        else if (str_eq(k, "pass"))
            read_value(i, g_pass);
        else if (str_eq(k, "mounts"))
            read_value(i, g_mounts);
        else if (str_eq(k, "clients"))
            read_value(i, g_clients);
        else if (str_eq(k, "uploading"))
            read_value(i, g_uploading);
        else if (str_eq(k, "active_file"))
            read_value(i, g_file);
        else if (str_eq(k, "active_bytes"))
            read_value(i, g_bytes);
        else if (str_eq(k, "speed_kbs"))
            read_value(i, g_speed);
        else if (str_eq(k, "aborted_files"))
            read_value(i, g_aborted);
        else if (str_eq(k, "need_restart"))
            read_value(i, g_restart);
        else if (str_eq(k, "error"))
            read_value(i, g_error);
    }

    if (str_eq(g_state, "running"))
    {
        g_started_once = true;
        if (g_mode != UI_CONFIRM_ABORT)
        {
            g_mode = UI_RUNNING;
        }
    }
    else if (str_eq(g_state, "stopping") || str_eq(g_state, "aborting"))
    {
        g_started_once = true;
        if (g_mode != UI_CONFIRM_ABORT)
        {
            g_mode = UI_STOPPING;
        }
    }
    else if (str_eq(g_state, "error"))
    {
        g_mode = UI_ERROR;
    }
    else if (str_eq(g_state, "stopped") && g_started_once)
    {
        g_mode = UI_DONE;
    }
}

make_label(Float:x, Float:y, size, Float:r, Float:g, Float:b)
{
    new label = CreateLabel(Disp2D(0));
    SetPos(label, x, y, BG_Z + 1.0, 0);
    SetColor(label, r, g, b, 1.0);
    SetOptionI(label, TAG("FSIZ"), size);
    SetOptionI(label, TAG("HALN"), ALIGN_LEFT);
    SetOptionS(label, TAG("UTF8"), "");
    return label;
}

make_centered_label(Float:y, size, Float:r, Float:g, Float:b)
{
    new label = CreateLabel(Disp2D(0));
    SetPos(label, 320.0, y, BG_Z + 6.0, 0);
    SetColor(label, r, g, b, 1.0);
    SetOptionI(label, TAG("FSIZ"), size);
    SetOptionI(label, TAG("HALN"), ALIGN_CENTER);
    Hide(label);
    return label;
}

/* A bar of RES_BAR2 across the screen at y (the bars of the ReNavi pages). */
make_bar(Float:y, Float:r, Float:g, Float:b, Float:a)
{
    new Float:tex_margins[4] = {0.5, 0.5, 0.5, 0.5};
    new Float:margins[4] = {0.5, 0.0, 0.5, 0.5};
    new bar = CreatePlane3x3(Disp2D(0));
    SetPos(bar, 320.0, y, BG_Z + 0.5, 0);
    SetScale(bar, 1280.0, 1.0, 1.0);
    SetColor(bar, r, g, b, a);
    SetTexture(bar, imgGetResource(RES_BAR2), 0, -1);
    SetOptionI(bar, TAG("ALPH"), BLEND_ADD);
    SetOptionP(bar, TAG("MGNT"), tex_margins, 4);
    SetOptionP(bar, TAG("MGN"), margins, 4);
}

init_ui()
{
    new bg = CreatePlane(Disp2D(0));
    SetPos(bg, 320.0, 240.0, BG_Z, 0);
    SetLocalScale(bg, 640.0, 480.0, 1.0);
    SetOptionI(bg, TAG("ZSRT"), ZSORT_BACKGROUND);
    SetColor(bg, 0.02, 0.05, 0.16, 1.0);

    make_bar(86.0, 1.0, 1.0, 1.0, 1.0);
    make_bar(392.0, 0.7, 0.8, 1.0, 0.7);

    get_text("title", g_text);
    new title = CreateLabel(Disp2D(0));
    SetPos(title, 600.0, 112.0, BG_Z + 1.0, 0);
    SetColor(title, 0.65, 0.85, 1.0, 0.95);
    SetOptionI(title, TAG("FSIZ"), 28);
    SetOptionI(title, TAG("HALN"), ALIGN_RIGHT);
    SetOptionS(title, TAG("UTF8"), g_text);

    g_status = make_label(56.0, 150.0, 22, 0.4, 1.0, 0.55);
    g_url = make_label(56.0, 188.0, 22, 1.0, 1.0, 1.0);
    g_cred = make_label(56.0, 220.0, 20, 0.9, 0.95, 1.0);
    g_mounts_label = make_label(56.0, 254.0, 17, 0.75, 0.85, 1.0);
    g_clients_label = make_label(56.0, 286.0, 18, 0.85, 0.9, 0.95);
    g_xfer = make_label(56.0, 318.0, 17, 1.0, 0.9, 0.45);
    g_extra = make_label(56.0, 350.0, 16, 1.0, 0.55, 0.45);
    g_hint1 = make_label(56.0, 436.0, 18, 0.8, 0.95, 1.0);
    g_hint2 = make_label(56.0, 460.0, 18, 1.0, 0.7, 0.6);

    /* The confirmation of the abort. */
    g_confirm_bg = CreatePlane(Disp2D(0));
    SetPos(g_confirm_bg, 320.0, 240.0, BG_Z + 5.0, 0);
    SetLocalScale(g_confirm_bg, 500.0, 170.0, 1.0);
    SetColor(g_confirm_bg, 0.18, 0.04, 0.06, 0.95);
    Hide(g_confirm_bg);
    g_confirm1 = make_centered_label(198.0, 20, 1.0, 0.45, 0.4);
    g_confirm2 = make_centered_label(236.0, 17, 1.0, 0.9, 0.9);
    g_confirm3 = make_centered_label(286.0, 18, 0.85, 0.95, 1.0);
}

show_confirm(bool:visible)
{
    if (visible)
    {
        set_label_text(g_confirm1, "confirm_title");
        set_label_text(g_confirm2, "confirm_msg");
        set_label_text(g_confirm3, "confirm_btns");
        Show(g_confirm_bg);
        Show(g_confirm1);
        Show(g_confirm2);
        Show(g_confirm3);
    }
    else
    {
        Hide(g_confirm_bg);
        Hide(g_confirm1);
        Hide(g_confirm2);
        Hide(g_confirm3);
    }
}

/* Empties the labels from the address down to the extra line. */
clear_details()
{
    set_label(g_url, "");
    set_label(g_cred, "");
    set_label(g_mounts_label, "");
    set_label(g_clients_label, "");
    set_label(g_xfer, "");
    set_label(g_extra, "");
}

refresh_ui()
{
    show_confirm(g_mode == UI_CONFIRM_ABORT);

    if (g_mode == UI_INIT)
    {
        SetColor(g_status, 0.8, 0.9, 1.0, 1.0);
        set_label_text(g_status, "st_starting");
        clear_details();
        set_label(g_hint1, "");
        set_label_text(g_hint2, "hint_back");
        return;
    }

    if (g_mode == UI_ERROR)
    {
        SetColor(g_status, 1.0, 0.35, 0.35, 1.0);
        set_label_text(g_status, "st_error");
        clear_details();
        if (str_eq(g_error, "no_net"))
            set_label_text(g_url, "err_no_net");
        else if (str_eq(g_error, "no_media"))
            set_label_text(g_url, "err_no_media");
        else
            set_label_text(g_url, "err_generic");
        set_label(g_hint1, "");
        set_label_text(g_hint2, "hint_back");
        return;
    }

    if (g_mode == UI_DONE)
    {
        SetColor(g_status, 0.5, 0.9, 1.0, 1.0);
        set_label_text(g_status, "st_stopped");
        clear_details();
        if (g_aborted[0] != 0)
        {
            set_label_value(g_xfer, "lbl_aborted", g_aborted);
        }
        if (str_eq(g_restart, "1") && g_aborted[0] == 0)
        {
            set_label_text(g_extra, "st_restarting");
            set_label(g_hint1, "");
        }
        else
        {
            set_label_text(g_hint1, "hint_close");
        }
        set_label(g_hint2, "");
        return;
    }

    /* UI_RUNNING, UI_STOPPING, UI_CONFIRM_ABORT */
    if (g_mode == UI_STOPPING)
    {
        SetColor(g_status, 1.0, 0.8, 0.3, 1.0);
        set_label_text(g_status, str_eq(g_state, "aborting") ? "st_aborting" : "st_stopping");
    }
    else
    {
        SetColor(g_status, 0.35, 1.0, 0.5, 1.0);
        set_label_text(g_status, "st_running");
    }

    if (g_port[0] != 0 && !str_eq(g_port, "21"))
        sprintf(g_line, "ftp://%s:%s", g_ip, g_port);
    else
        sprintf(g_line, "ftp://%s", g_ip);
    set_label(g_url, g_line);

    get_text("lbl_user", g_text);
    get_text("lbl_pass", g_text2);
    sprintf(g_line, "%s %s     %s %s", g_text, g_user, g_text2, g_pass);
    set_label(g_cred, g_line);

    set_label_value(g_mounts_label, "lbl_mounts", g_mounts);
    set_label_value(g_clients_label, "lbl_clients", g_clients);

    if (g_file[0] != 0)
    {
        if (g_speed[0] != 0 && !str_eq(g_speed, "0"))
        {
            sprintf(g_line, "%s  (%s KB/s)", g_file, g_speed);
            set_label(g_xfer, g_line);
        }
        else
        {
            set_label(g_xfer, g_file);
        }
    }
    else
    {
        set_label_text(g_xfer, "lbl_idle");
    }
    set_label(g_extra, "");

    if (g_mode == UI_STOPPING)
    {
        set_label(g_hint1, "");
    }
    else
    {
        set_label_text(g_hint1, "hint_stop");
    }
    set_label_text(g_hint2, "hint_abort");
}

go_topmenu()
{
    g_exiting = true;
    if (g_db_ok)
    {
        datClose();
        g_db_ok = false;
    }
    xmlLoadStart("$$BUILDIN_TOPMENU$$", _, _, XMLLOAD_MAIN);
    for (;;)
    {
        sleep;
    }
}

handle_pad()
{
    new pressed;
    PadState(_, pressed, _, _, -1);
    pressed |= g_pad_latch;
    g_pad_latch = 0;
    if (g_exiting || pressed == 0)
    {
        return;
    }

    switch (g_mode)
    {
    case UI_CONFIRM_ABORT:
        if (pressed & PAD_CIRCLE)
        {
            sndSePlay(SE_DECIDE);
            send_cmd("stop_abort");
            g_mode = UI_STOPPING;
            g_state = "aborting";
            refresh_ui();
        }
        else if (pressed & PAD_CROSS)
        {
            sndSePlay(SE_CANCEL);
            g_mode = str_eq(g_state, "stopping") ? UI_STOPPING : UI_RUNNING;
            refresh_ui();
        }
    case UI_RUNNING:
        if (pressed & PAD_CIRCLE)
        {
            sndSePlay(SE_DECIDE);
            send_cmd("stop_soft");
            g_mode = UI_STOPPING;
            g_state = "stopping";
            refresh_ui();
        }
        else if (pressed & PAD_CROSS)
        {
            sndSePlay(SE_CANCEL);
            g_mode = UI_CONFIRM_ABORT;
            refresh_ui();
        }
    case UI_STOPPING:
        if (pressed & PAD_CROSS)
        {
            sndSePlay(SE_CANCEL);
            g_mode = UI_CONFIRM_ABORT;
            refresh_ui();
        }
    case UI_DONE:
        if (pressed & (PAD_CIRCLE | PAD_CROSS))
        {
            sndSePlay(SE_DECIDE);
            if (str_eq(g_restart, "1"))
            {
                send_cmd("ack_restart");
                set_label_text(g_extra, "st_restarting");
            }
            else
            {
                go_topmenu();
            }
        }
    case UI_ERROR, UI_INIT:
        if (pressed & PAD_CROSS)
        {
            sndSePlay(SE_CANCEL);
            go_topmenu();
        }
    }
}

main()
{
    /* The page draws its own button hints: no pad help, or there are two "Back". */
    SetSystemParam(SYS_PADHELP, 0);
    init_ui();

    g_mode = UI_INIT;
    g_started_once = false;
    g_exiting = false;
    g_poll = 0;

    g_db_ok = open_db();
    if (g_db_ok)
    {
        send_cmd("start");
    }
    else
    {
        g_mode = UI_ERROR;
        g_error = "db_fail";
    }
    refresh_ui();

    for (;;)
    {
        handle_pad();
        if (++g_poll >= POLL_FRAMES)
        {
            g_poll = 0;
            if (g_db_ok && !g_exiting)
            {
                poll_state();
                refresh_ui();
            }
        }
        sleep;
    }
}
