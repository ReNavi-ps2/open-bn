/*
 * /opt0/bn/script/game/game.bnx: Small 2.1.0, sc -d0 -t0 -\ -C+ -P+ -;+ -iinclude
 * The game channel: radio buttons choose the album (ALBUM_*): the favorite games, the recently started ones, the
 * games installed on the hard disk, the disc images on USB storage, on a memory card emulator and of PS1 games, or
 * the disc in the drive; the album shows their icons and a box with the title of the selected one. Circle starts the
 * game (a disc image through our launcher), triangle opens its option menu (add to or remove from the favorites,
 * delete, information, manual, PS1 settings).
 */

#include <core>
#include <bn>

#pragma dynamic 2048

/* Indexes of g_option_groups. */
const OPTIONS_GAME = 0;            /* a game of the hard disk */
const OPTIONS_FAVORITE = 2;        /* a favorite game of the hard disk */
const OPTIONS_FAVORITE_MANUAL = 3; /* the same with a manual */
const OPTIONS_MANUAL = 4;          /* a game of the hard disk with a manual */
const OPTIONS_PS1 = 5;             /* the PS1 settings */
const OPTIONS_DISC_SPEED = 6;
const OPTIONS_TEXTURE_MAPPING = 7;
const OPTIONS_IMAGE = 8;           /* a disc image */
const OPTIONS_FAVORITE_IMAGE = 9;  /* a favorite disc image */
const OPTIONS_PS1_IMAGE = 10;      /* a PS1 disc image */
const OPTIONS_PS1_FAV_IMAGE = 11;  /* a favorite PS1 disc image */
const OPTIONS_NEUTRINO = 12;       /* Neutrino per-game / global settings */
const OPTIONS_NEUTRINO_VMODE = 13; /* Neutrino video mode submenu */
const OPTIONS_NEUTRINO_LOGO = 14;  /* Neutrino PS2 logo submenu */

/* PS1DiscSpeed and PS1TextureMapping (aval), the options of the PS1 driver, in the order of their menu items. */
const DISC_SPEED_STANDARD = 0;
const DISC_SPEED_FAST = 1;
const TEXTURE_STANDARD = 0;
const TEXTURE_SMOOTH = 1;

/*
 * The items of the option menu of a game (optmenu1, optmenu4 and on the favorites optmenu3, optmenu_sort, which the
 * page gives these items) and of the PS1 settings (optmenu_ps1drv). Sony's first item added the game to the
 * navigation menu; ours adds it to the favorites, or removes it there. The menus of a disc image (optmenu_usb,
 * optmenu_usbfav) have favorites, information and Neutrino settings; PS1 images (optmenu_ps1, optmenu_ps1fav) omit
 * Neutrino settings.
 */
const ITEM_FAVORITE = 0;
const ITEM_DELETE = 1;
const ITEM_INFORMATION = 2;
const ITEM_MANUAL = 3;
const ITEM_DISC_SPEED = 0;
const ITEM_TEXTURE_MAPPING = 1;
const ITEM_IMG_FAVORITE = 0;
const ITEM_IMG_INFORMATION = 1;
const ITEM_IMG_NEUTRINO = 2;

/* Neutrino per-game / global config bitfield stored in sce_game.content_type (content_attr = ATTR_NEUTRINO_CFG). */
const NCFG_M0 = 0x0001;            /* Fast reads (-gc=0) */
const NCFG_M2 = 0x0004;            /* Synchronous reads (-gc=2) */
const NCFG_M3 = 0x0008;            /* Unhook syscalls (-gc=3) */
const NCFG_M5 = 0x0020;            /* Emulate DVD-DL (-gc=5) */
const NCFG_M7 = 0x0080;            /* Fix game buffer overrun (-gc=7) */
const NCFG_COMPAT_MASK = 0x00AD;
const NCFG_COMPAT_CUSTOM = 0x0100; /* per-game overrides global compat modes */
const NCFG_GSM_SHIFT = 9;          /* 0=Default, 1=Off, 2=fp1, 3=fp2, 4=1080ix1, 5=1080ix2, 6=1080ix3 */
const NCFG_GSM_MASK = 0x7;
const NCFG_LOGO_SHIFT = 12;        /* 0=Default, 1=Off, 2=On */
const NCFG_LOGO_MASK = 0x3;

new NCFG_GLOBAL_URI[] = "__default__";
new g_ncfg_uri[64];
public g_ncfg_val;
new g_ncfg_def_val;
public g_ncfg_global;

#include "gamedb.inc"

#include "devimage.inc"

#include "stdmenu.inc"
#include "genmenu.inc"
#include "scroll.inc"

forward Float:get_node_x(node);
forward Float:get_node_y(node);
forward Float:get_node_z(node);

#include "wait.inc"

#include "tag.inc"

#include <float>

#include "imgsync.inc"

/* Sleeps until a message msg arrives. */
wait_message(msg, &a, &b, &c, &d)
{
    while (!FindMessage(msg, a, b, c, d))
    {
        sleep;
    }
}

/* Returns whether str is a packed string. */
is_packed(str[])
{
    return str[0] <= 0 || str[0] > 255;
}

/* Copies the packed or unpacked string src into dest, at most maxlen cells. */
copy_string(dest[], src[], maxlen)
{
    new len = strlen(src) + 1;
    if (is_packed(src))
    {
        len = (len + 3) / 4;
    }
    len = min(len, maxlen);
    for (new i; i < len; i++)
    {
        dest[i] = src[i];
    }
}

/* Appends src to dest (maxlen cells), packed or unpacked like dest. */
append_string(dest[], src[], maxlen)
{
    new dest_len;
    new src_len;
    new i;
    new room;
    dest_len = strlen(dest);
    src_len = strlen(src);
    if (is_packed(dest))
    {
        room = maxlen * 4 - dest_len - 1;
        if (is_packed(src))
        {
            i = 0;
            for (; i < src_len && i < room; i++)
            {
                dest{dest_len + i} = src{i};
            }
        }
        else
        {
            i = 0;
            for (; i < src_len && i < room; i++)
            {
                dest{dest_len + i} = src[i];
            }
        }
        new pad = 4 - (dest_len + i) % 4;
        for (new j; j < pad; j++)
        {
            dest{dest_len + i + j} = 0;
        }
    }
    else
    {
        room = maxlen - dest_len - 1;
        if (is_packed(src))
        {
            i = 0;
            for (; i < src_len && i < room; i++)
            {
                dest[dest_len + i] = src{i};
            }
        }
        else
        {
            i = 0;
            for (; i < src_len && i < room; i++)
            {
                dest[dest_len + i] = src[i];
            }
        }
        dest[dest_len + i] = 0;
    }
    return;
}

#include "xmlsync.inc"

/* Same as get_tag_attr2 of text.inc. */
get_tag_attr(tag[], id[], attr[], value[], maxlen)
{
    if (0 == tag[0] || 0 == id[0])
    {
        return 0;
    }
    new node = domFindTag(domRoot(), tag, id, 0);
    if (node)
    {
        new len = domGetData(node, attr, value, maxlen);
        if (0 == strcmp(attr, "src") || 0 == strcmp(attr, "href"))
        {
            xmlMakeFullPath(value, maxlen);
        }
        return len;
    }
    return 0;
}

#include "text.inc"

#include "imgdec.inc"

#include "misc.inc"

new g_db_name[] = "game";
new g_shadow_colors[4] = {0x5F000000, 0x5F000000, 0x5F000000, 0x5F000000}; /* the "SCL4" of the shadowed labels */

#include "string.inc"

#include "dom.inc"

#include "bootnative.inc"

#include "disc.inc"

#include "layout.inc"

new g_common_bg_name[] = "SCEI:CommonBG";

/* Loads the page of "LINK" link_id as the common background, unless the background window already shows it. */
load_common_bg(link_id[], Float:fade_time)
{
    {
        new name[256];
        if (wndGetName(WND_BG, name, 256) && 0 == strcmp(name, g_common_bg_name))
        {
            return;
        }
    }
    new url[256];
    get_tag_attr("LINK", link_id, "href", url, 256);
    xmlLoadStart(url, g_common_bg_name, _, XMLLOAD_BG);
    wait_xml_load();
    fade_in_background(fade_time);
}

#include "background.inc"

#include "bgmode.inc"

/* Makes the camera of the background window follow this camera, by these shares of its position and rotation. */
link_bg_camera(Float:pos_follow, rot_follow)
{
    new bg_scene = wndGetScene(WND_BG);
    if (bg_scene)
    {
        SendMessage(bg_scene, TAG("LINK"), Camera(0), pos_follow, rot_follow, 0);
    }
}

#include "fileop.inc"

#include "focus.inc"

/* Same as send_focus of dom.inc. */
send_focus2(obj, target, z_offset, Float:sharp, Float:extra_w, Float:extra_h, Float:move_time, smoothing, blinking)
{
    if (!obj)
    {
        return;
    }
    SendMessage(obj, TAG("FOC0"), target, TAG(""), z_offset, sharp);
    SendMessage(obj, TAG("FOC1"), extra_w, extra_h, move_time, smoothing);
    SendMessage(obj, TAG("FOC2"), blinking, 0, 0, 0);
}

public stdmenu_curr_group; /* the MENUGROUP element of the option menu shown */

/* Makes the MENUGROUP element id the current one; returns whether it exists. */
find_menu_group(id[])
{
    stdmenu_curr_group = domFindTag(domRoot(), "MENUGROUP", id, 0);
    if (stdmenu_curr_group)
    {
        return 1;
    }
    return 0;
}

#include "validate.inc"

/* Reads the retgroup and retitem of the menu: the menu and the item to go back to; returns 0 if there are none. */
get_menu_return(ret_group[], ret_item[], group_len, item_len)
{
    if (!stdmenu_curr_group)
    {
        return 0;
    }
    if (!domGetData(stdmenu_curr_group, "retgroup", ret_group, group_len))
    {
        return 0;
    }
    if (!domGetData(stdmenu_curr_group, "retitem", ret_item, item_len))
    {
        return 0;
    }
    return 1;
}

/* Reads the label of the TITLE element of the menu; returns 0 if there is none. */
get_menu_title(label[], maxlen)
{
    if (!stdmenu_curr_group)
    {
        return 0;
    }
    new title = domFirstChild(stdmenu_curr_group, "TITLE");
    if (!title)
    {
        return 0;
    }
    if (!domGetData(title, "label", label, maxlen))
    {
        return 0;
    }
    return 1;
}

/* Returns the number of items of the current menu group, -1 without one. */
count_menu_items()
{
    new count;
    if (!stdmenu_curr_group)
    {
        return -1;
    }
    for (new node = domFirstChild(stdmenu_curr_group, "ITEM"); node; node = domNext(node, "ITEM"))
    {
        count++;
    }
    return count;
}

/* Returns the index of the item with that id in the current menu group, -1 if there is none. */
find_menu_item_index(id[])
{
    new index;
    if (!stdmenu_curr_group)
    {
        return -1;
    }
    for (new node = domFirstChild(stdmenu_curr_group, "ITEM"); node; node = domNext(node, "ITEM"))
    {
        new value[64];
        domGetData(node, "id", value, 64);
        if (!strcmp(value, id))
        {
            return index;
        }
        index++;
    }
    return -1;
}

/* Reads attribute attr of item index of the menu; returns 0 if there is no such item. */
get_item_attr(index, attr[], value[], maxlen)
{
    new i;
    if (!stdmenu_curr_group || index < 0)
    {
        return 0;
    }
    new node;
    node = domFirstChild(stdmenu_curr_group, "ITEM");
    for (; node && i < index; node = domNext(node, "ITEM"))
    {
        i++;
    }
    if (!node)
    {
        return 0;
    }
    return domGetData(node, attr, value, maxlen);
}

/*
 * Runs on the object of pop_std_menu: waits for "INIT" (manager, side, result, mode), shows the title and a
 * general_menu of the items of the MENUGROUP group (MENU_MODE_GROUP) and of those the page adds (count_extra_items),
 * and, when a push leads to another menu, sends "TITL", "GRUP", "IDTY" and "FNSH" (result, mode, selected
 * index) to the manager.
 */
public std_menu_core()
{
    new title[64];
    GetArg("title", title, 64);
    new group[64];
    GetArg("group", group, 64);
    new id[64];
    GetArg("id", id, 64);
    sleep;
    new self = Self();
    new Float:screen_w;
    new Float:screen_h;
    get_screen_size3(screen_w, screen_h);
    new manager;
    new result;
    new side;
    new mode;
    {
        new init_manager;
        new init_side;
        new init_result;
        new init_mode;
        wait_message(TAG("INIT"), init_manager, init_side, init_result, init_mode);
        manager = init_manager;
        side = init_side;
        result = init_result;
        mode = init_mode;
        g_ncfg_val = GetPubVar(manager, "g_ncfg_val");
        g_ncfg_global = GetPubVar(manager, "g_ncfg_global");
    }
    find_menu_group(group);
    if (MENU_MODE_GROUP == mode)
    {
        get_menu_title(title, 64);
    }
    sleep;
    new title_label;
    new menu;
    new scroll_bar;
    rebuild:
    new selected;
    new item_count;
    if (MENU_MODE_GROUP == mode)
    {
        item_count = item_count + count_menu_items();
        selected = find_menu_item_index(id);
        if (selected < 0)
        {
            selected = 0;
        }
    }
    sleep;
    item_count = item_count + count_extra_items(side, result, mode, title, group, id, selected);
    if (item_count <= 0 || selected < 0)
    {
        goto finish;
    }
    title_label = CreateLabel(self);
    {
        new Float:x;
        new Float:y;
        get_list_title_pos(0, item_count, 1, x, y);
        SetPos(title_label, 0.0 * screen_w, screen_h * y, 0.0, 0);
        SetColor(title_label, 0.902, 0.902, 0.215, 0.0);
        AnimColor(title_label, 0.902, 0.902, 0.215, 1.0, 300.0, 0.0, ANIM_FUNC_LINEAR);
        SetOptionI(title_label, TAG("FONT"), FontID(0));
        SetOptionS(title_label, TAG("UTF8"), title);
        SetOptionI(title_label, TAG("FSIZ"), 17);
        SetOptionI(title_label, TAG("ZSRT"), ZSORT_OVERLAY);
        SetOptionI(title_label, TAG("HALN"), ALIGN_CENTER);
        SetOptionI(title_label, TAG("VALN"), ALIGN_CENTER);
    }
    sleep;
    menu = CreateNull(self);
    new columns = 1;
    new rows = 5;
    {
        new Float:y;
        get_list_top(item_count, 1, y);
        SetPos(menu, 0.0 * screen_w, screen_h * y, 0.0, 0);
        SetOptionI(menu, TAG("ZSRT"), ZSORT_OVERLAY);
        AttachScript(menu, "general_menu", "general_menu");
        SetPubVar(menu, "manager", Self());
        SetPubVar(menu, "focus", GetPubVar(manager, "focus_glowfly"));
        SetPubVar(menu, "pad_enable", PAD_CROSS);
        rows = item_count >= 8 ? 8 : item_count;
        SendMessage(menu, TAG("INUM"), item_count, 0, 0, 0);
        SendMessage(menu, TAG("CLRW"), columns, rows, 0, 0);
        SendMessage(menu, TAG("PADL"), -1, 1, 0, 0);
        SendMessage(menu, TAG("DIST"), 0, 0.0583 * screen_h, 0, 0);
        SendMessage(menu, TAG("MGIN"), 2, 2, 0, 0);
        SendMessage(menu, TAG("MODE"), MENU_TYPE_POPUP, SCROLL_LINE, 0, 0);
        SendMessage(menu, TAG("ANIM"), 200.0, 0, ANIM_FUNC_EXPONENT, 0);
        SendMessage(menu, TAG("OFFA"), -1.0, 0, 0, 0);
        SendMessage(menu, TAG("IDLA"), 1.0, 0, 0, 0);
        SendMessage(menu, TAG("REPT"), 100.0, 100.0, 0, 0);
        SendMessage(menu, TAG("SLCT"), selected, 0, 0, 0);
        SendMessage(menu, TAG("FOCS"), TAG("FRST"), 0, 0, 0);
    }
    sleep;
    if (item_count > rows * columns)
    {
        scroll_bar = CreateNull(self);
        new Float:bar_x;
        new Float:bar_y;
        new Float:list_x;
        new bar_side;
        if (side == MENU_SIDE_RIGHT)
        {
            bar_side = MENU_SIDE_RIGHT;
        }
        get_list_pos(bar_side, item_count, 1, list_x, bar_y);
        get_scroll_bar_pos(bar_side, item_count, 1, bar_x, bar_y);
        SetPos(scroll_bar, screen_w * (bar_x - list_x), screen_h * bar_y, 0.0, 0);
        get_list_body_height(item_count, 1, bar_y);
        SetOptionI(scroll_bar, TAG("ZSRT"), ZSORT_OVERLAY);
        AttachScript(scroll_bar, _, "scroll_bar");
        SetPubVar(scroll_bar, "manager", Self());
        SetPubVar(scroll_bar, "focus", GetPubVar(manager, "focus_glowfly"));
        SetPubVar(scroll_bar, "height", screen_h * (bar_y + 0.0583 * 2.0));
    }
    sleep;
    for (; ; )
    {
        result = 0;
        new msg;
        new a;
        new b;
        new c;
        /* "ITEM" (menu, path, index): create the item of index; "PUSH" (index, button, item). */
        while (RecvMessage(msg, a, b, c))
        {
            if (msg == TAG("ITEM"))
            {
                if (a == menu)
                {
                    new index = c;
                    new label[64];
                    if (MENU_MODE_GROUP == mode)
                    {
                        get_item_attr(index, "label", label, 64);
                    }
                    fill_menu_item(side, mode, index, group, label);
                    new item = create_label_item(b, label);
                    SendMessage(a, TAG("ITEM"), item, c, 0, 0);
                }
            }
            if (msg == TAG("PUSH"))
            {
                SendMessage(menu, TAG("PUSH"), 0, 0, 0, 0);
                SendMessage(menu, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
                selected = a;
                if (MENU_MODE_GROUP == mode)
                {
                    get_item_attr(selected, "id", id, 64);
                }
                result = handle_menu_push(manager, side, mode, selected, b, title, group, id);
                if (MENU_MODE_GROUP == mode)
                {
                    apply_result(result, selected, group, id);
                }
                if (result < MENU_REOPEN)
                {
                    SendMessage(menu, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
                }
            }
        }
        if (scroll_bar)
        {
            new scroll_top = GetPubVar(menu, "scroll_top");
            SetPubVar(scroll_bar, "top", float(scroll_top) / float(item_count));
            SetPubVar(scroll_bar, "length", float(rows * columns) / float(item_count));
        }
        if (result >= MENU_REDRAW)
        {
            SetSystemParam(SYS_PADHELP, 0);
            SendMessage(menu, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
            break;
        }
        if (ScriptState(menu) == SCRIPT_FINISHED)
        {
            break;
        }
        sleep;
    }
    finish:
    if (result >= MENU_REOPEN)
    {
        SendMessageStr(manager, TAG("TITL"), title);
        SendMessageStr(manager, TAG("GRUP"), group);
        SendMessageStr(manager, TAG("IDTY"), id);
        SendMessage(manager, TAG("FNSH"), result, mode, selected, 0);
    }
    if (menu)
    {
        SendMessage(menu, TAG("FADE"), 0, 300.0, 0, 0);
    }
    if (title_label)
    {
        AnimColor(title_label, 0.902, 0.902, 0.215, 0.0, 300.0, 0.0, ANIM_FUNC_LINEAR);
    }
    wait_ms(300);
    if (menu)
    {
        Destroy(menu);
        menu = 0;
    }
    if (scroll_bar)
    {
        Destroy(scroll_bar);
        scroll_bar = 0;
    }
    if (title_label)
    {
        Destroy(title_label);
        title_label = 0;
    }
    if (result == MENU_REDRAW)
    {
        goto rebuild;
    }
    return selected;
}

/*
 * Shows the option menu of the MENUGROUP group (prefix is not used) with item select selected, on the left of
 * the screen (flags & 0x3 is 0 or 2) or on the right (1), over a dark backdrop if flags & 0x300, and the menus
 * it leads to; returns the result, MENU_CLOSED or MENU_ITEM + the chosen index.
 */
pop_std_menu(prefix[], group[], flags, select)
{
    new result;
    new mode;
    new side = flags & 0x3;
    new Float:screen_w;
    new Float:screen_h;
    get_screen_size3(screen_w, screen_h);
    new menu_obj = CreateNull(Disp2D(0));
    if (MENU_SIDE_LEFT == side || side == 2)
    {
        new Float:x;
        new Float:y;
        get_list_pos(MENU_SIDE_LEFT, 5, 1, x, y);
        SetPos(menu_obj, screen_w * x, 0.0, 0.0, 0);
    }
    else if (side == MENU_SIDE_RIGHT)
    {
        new Float:x;
        new Float:y;
        get_list_pos(MENU_SIDE_RIGHT, 5, 1, x, y);
        SetPos(menu_obj, screen_w * x, 0.0, 0.0, 0);
    }
    new backdrop;
    new backdrop_kind = flags & 0x300;
    if (0 != backdrop_kind)
    {
        backdrop = CreatePlane(Disp2D(0));
        if (MENU_SIDE_LEFT == side)
        {
            SetPos(backdrop, 0.25 * screen_w, 0.5 * screen_h, 0.0, 0);
        }
        else if (side == MENU_SIDE_RIGHT)
        {
            SetPos(backdrop, 0.75 * screen_w, 0.5 * screen_h, 0.0, 0);
        }
        SetLocalScale(backdrop, 0.5 * screen_w, 2.0 * (0.364 * screen_h), 0.0);
        SetColor(backdrop, 0.0, 0.0, 0.0, 0.0);
        AnimColor(backdrop, 0.0, 0.0, 0.0, 0.3, 500.0, 0.0, ANIM_FUNC_LINEAR);
        SetOptionI(backdrop, TAG("ZSRT"), ZSORT_BACKGROUND);
        if (backdrop_kind == MENU_BACKDROP_FADED)
        {
            SetOptionI(backdrop, TAG("FDEG"), 1);
        }
    }
    new cur_title[64];
    new cur_group[64];
    new cur_id[64];
    copy_string(cur_group, prefix, 64);
    copy_string(cur_group, group, 64);
    find_menu_group(cur_group);
    if (!get_item_attr(select, "id", cur_id, 64))
    {
        cur_id = "";
    }
    sleep;
    for (; ; )
    {
        new args[256];
        sprintf(args, "title = %s ; group = %s ; id = %s", cur_title, cur_group, cur_id);
        AttachScript(menu_obj, "std_menu_core", _, args);
        SendMessage(menu_obj, TAG("INIT"), Self(), side, result, mode);
        for (; ; )
        {
            new msg;
            new a;
            new b;
            new c;
            new str[64];
            while (RecvMessageStr(msg, str, 64))
            {
                if (msg == TAG("TITL"))
                {
                    copy_string(cur_title, str, 64);
                }
                if (msg == TAG("GRUP"))
                {
                    copy_string(cur_group, str, 64);
                }
                if (msg == TAG("IDTY"))
                {
                    copy_string(cur_id, str, 64);
                }
            }
            if (FindMessage(TAG("FNSH"), a, b, c))
            {
                result = a;
                mode = b;
            }
            if (ScriptState(menu_obj) == SCRIPT_FINISHED)
            {
                break;
            }
            sleep;
        }
        if (result >= MENU_CANCEL)
        {
            break;
        }
    }
    if (0 != backdrop)
    {
        AnimColor(backdrop, 0.0, 0.0, 0.0, 0.0, 300.0, 0.0, ANIM_FUNC_LINEAR);
        wait_ms(300);
        Destroy(backdrop);
    }
    if (menu_obj)
    {
        Destroy(menu_obj);
    }
    return result;
}

/* Sets the group and id of the menu that result leads to from item index; MENU_CLOSED if there is none. */
apply_result(&result, index, group[], id[])
{
    if (result == MENU_RETURN)
    {
    }
    else if (result == MENU_SUBMENU)
    {
        new sub_group[64];
        get_item_attr(index, "subgroup", sub_group, 64);
        printf("%s -------------\n", sub_group);
        if (!strcmp(sub_group, ""))
        {
            printf("WARNING: nothing sub item !!\n");
        }
        else
        {
            set_menu_return(sub_group, group, id);
            copy_string(group, sub_group, 64);
        }
    }
    else if (result == MENU_BACK)
    {
        new ret_group[64];
        new ret_item[64];
        get_menu_return(ret_group, ret_item, 64, 64);
        printf(" %d, %s, %s, %s, %s \n", index, group, id, ret_group, ret_item);
        if (!strcmp(ret_group, "") || !strcmp(ret_item, ""))
        {
            printf("WARNING: nothing return menu !!\n");
            result = MENU_CLOSED;
        }
        else
        {
            copy_string(group, ret_group, 64);
            copy_string(id, ret_item, 64);
        }
    }
}

/* Creates a shadowed label item of an option menu. */
create_label_item(parent, label[])
{
    new item;
    item = CreateLabelShadow(parent);
    SetOptionP(item, TAG("SCL4"), g_shadow_colors, 4);
    SetOptionI(item, TAG("SX64"), 2 * 64);
    SetOptionI(item, TAG("SY64"), 2 * 64);
    SetColor(item, 0.215, 0.708, 0.999, 0.0);
    SetOptionI(item, TAG("ALPH"), BLEND_ADD);
    SetOptionI(item, TAG("FONT"), FontID(0));
    SetOptionS(item, TAG("UTF8"), label);
    SetOptionI(item, TAG("FSIZ"), 15);
    SetOptionI(item, TAG("HALN"), ALIGN_CENTER);
    SetOptionI(item, TAG("VALN"), ALIGN_CENTER);
    AttachScript(item, "label_item", "label_item");
    SetPubVar(item, "pad_enable", PAD_CIRCLE);
    return item;
}

new g_focus_box; /* the box beside the album with the title and the number of the selected game */

/* Creates the box at x, y (a focus_box part) unless it exists. */
create_focus_box(Float:x, Float:y)
{
    if (!g_focus_box)
    {
        g_focus_box = CreateNull(Disp2D(0));
        SetPos(g_focus_box, x, y, 0.0, 0);
        SetOptionI(g_focus_box, TAG("ZSRT"), ZSORT_OVERLAY);
        AttachScript(g_focus_box, _, "focus_box");
    }
}

/* Sets header line 0 to 2 of the box. */
set_box_header(line, text[])
{
    if (g_focus_box)
    {
        switch (line)
        {
            case 0:
            {
                SendMessageStr(g_focus_box, TAG("HED0"), text);
            }
            case 1:
            {
                SendMessageStr(g_focus_box, TAG("HED1"), text);
            }
            case 2:
            {
                SendMessageStr(g_focus_box, TAG("HED2"), text);
            }
        }
    }
}

set_box_footer(text[])
{
    if (g_focus_box)
    {
        SendMessageStr(g_focus_box, TAG("FOOT"), text);
    }
}

/* Fades the whole box to alpha and its color to red, green, blue. */
fade_box(Float:alpha, Float:duration, Float:red, Float:green, Float:blue)
{
    if (g_focus_box)
    {
        SendMessage(g_focus_box, TAG("FADE"), alpha, duration, 0, 0);
        SendMessage(g_focus_box, TAG("FCOL"), red, green, blue, duration);
    }
}

/* Fades the header of the box to alpha and its color to red, green, blue. */
fade_box_header(Float:alpha, Float:duration, Float:red, Float:green, Float:blue)
{
    if (g_focus_box)
    {
        SendMessage(g_focus_box, TAG("FAD1"), alpha, duration, 0, 0);
        SendMessage(g_focus_box, TAG("FCL1"), red, green, blue, duration);
    }
}

/* Fades the footer of the box to alpha and its color to red, green, blue. */
fade_box_footer(Float:alpha, Float:duration, Float:red, Float:green, Float:blue)
{
    if (g_focus_box)
    {
        SendMessage(g_focus_box, TAG("FAD2"), alpha, duration, 0, 0);
        SendMessage(g_focus_box, TAG("FCL2"), red, green, blue, duration);
    }
}

set_box_focus(focus_obj)
{
    if (g_focus_box)
    {
        SetPubVar(g_focus_box, "focus", focus_obj);
    }
}

/* Moves the focus onto slot of the box. */
focus_box_slot(slot)
{
    if (g_focus_box)
    {
        SendMessage(g_focus_box, TAG("FOCS"), slot, 0, 0, 0);
    }
}

unfocus_box()
{
    if (g_focus_box)
    {
        SendMessage(g_focus_box, TAG("FOUT"), 0, 0, 0, 0);
    }
}

set_box_title(text[])
{
    set_box_header(0, text);
}

/* Shows text, the position of the save in the album, in the footer of the box. */
set_box_counter(text[])
{
    set_box_footer(text);
}

/* Shows the image url as the violence icon of the box; an empty url hides it. */
set_box_violence_icon(url[])
{
    if (g_focus_box)
    {
        SendMessageStr(g_focus_box, TAG("VICN"), url);
    }
}

/* Shows the image url as the copyright image of the box; an empty url hides it. */
set_box_copyright(url[])
{
    if (g_focus_box)
    {
        SendMessageStr(g_focus_box, TAG("CPYI"), url);
    }
}

new g_device_image;
new Float:g_device_x = 130.0;
new Float:g_device_y = 350.0;
new Float:g_device_w = 512.0;
new Float:g_device_h = 512.0;

/* Creates the plane of the device image (a device_image part), transparent until shown. */
create_device_image()
{
    g_device_image = CreatePlane(Camera(0));
    SetPos(g_device_image, g_device_x, g_device_y, 0.0, Disp2D(0));
    SetRot(g_device_image, 0.0, 0.0, 0.0, Disp2D(0), 0);
    SetColor(g_device_image, 1.0, 1.0, 1.0, 0.0);
    SetScale(g_device_image, g_device_w, g_device_h, 1.0);
    SetOptionI(g_device_image, TAG("ZSRT"), ZSORT_BACKGROUND);
    SetOptionI(g_device_image, TAG("ALPH"), BLEND_ADD);
    SetOptionF(g_device_image, TAG("ZOFS"), -100.0);
    AttachScript(g_device_image, _, "device_image");
}

/* Shows the image of device, DEVICE_*, or none. */
show_device_image(device)
{
    if (!g_device_image)
    {
        return;
    }
    if (device == DEVICE_DISC)
    {
        SendMessageStr(g_device_image, TAG("IMAG"), "file:/opt0/bn/data/tex/device_image/disc.tm2");
        SendMessage(g_device_image, TAG("POS"), g_device_x, g_device_y - 15.0, 0, 0);
    }
    else if (device == DEVICE_HDD)
    {
        SendMessageStr(g_device_image, TAG("IMAG"), "file:/opt0/bn/data/tex/device_image/hdd.tm2");
        SendMessage(g_device_image, TAG("POS"), g_device_x, g_device_y, 0, 0);
    }
    else if (device == DEVICE_MC)
    {
        SendMessageStr(g_device_image, TAG("IMAG"), "file:/opt0/bn/data/tex/device_image/mc.tm2");
        SendMessage(g_device_image, TAG("POS"), g_device_x - 30.0, 5.0 + g_device_y, 0, 0);
    }
    else if (device == DEVICE_USB)
    {
        SendMessageStr(g_device_image, TAG("IMAG"), "file:/opt0/bn/data/tex/device_image/usb.tm2");
        SendMessage(g_device_image, TAG("POS"), 30.0 + g_device_x, g_device_y, 0, 0);
    }
    else
    {
        SendMessageStr(g_device_image, TAG("IMAG"), "");
    }
}

new g_caption_labels2[2][2]; /* two pairs of lines, shown in turn */
new g_caption_index2;
new Float:g_caption_x2;
new Float:g_caption_y2;

/* Creates the labels of show_caption2, with a shadow if shadow. */
create_captions(shadow)
{
    new i;
    new j;
    {
        new Float:screen_w;
        new Float:screen_h;
        get_screen_size3(screen_w, screen_h);
        g_caption_x2 = 0.546875 * screen_w;
        g_caption_y2 = 0.5 * screen_h;
    }
    i = 0;
    for (; i < 2; i++)
    {
        j = 0;
        for (; j < 2; j++)
        {
            if (!shadow)
            {
                g_caption_labels2[i][j] = CreateLabel(Disp2D(0));
            }
            else
            {
                g_caption_labels2[i][j] = CreateLabelShadow(Disp2D(0));
            }
            SetPos(g_caption_labels2[i][j], g_caption_x2, g_caption_y2, 0.0, 0);
            SetOptionI(g_caption_labels2[i][j], TAG("FONT"), FontID(0));
            SetOptionI(g_caption_labels2[i][j], TAG("HALN"), ALIGN_LEFT);
            SetOptionI(g_caption_labels2[i][j], TAG("VALN"), ALIGN_CENTER);
            SetOptionI(g_caption_labels2[i][j], TAG("FSIZ"), 17);
            if (shadow)
            {
                SetOptionP(g_caption_labels2[i][j], TAG("SCL4"), g_shadow_colors, 4);
                SetOptionI(g_caption_labels2[i][j], TAG("SX64"), 2 * 64);
                SetOptionI(g_caption_labels2[i][j], TAG("SY64"), 2 * 64);
            }
            SetColor(g_caption_labels2[i][j], 0.7843, 0.7843, 0.7843, 0.0);
        }
    }
}

/* Same as show_caption of string.inc, with globals of its own. */
show_caption2(line1[] = "", line2[] = "", Float:target_a, Float:duration, Float:delay)
{
    new incoming = g_caption_index2;
    g_caption_index2 = ++g_caption_index2 & 1;
    new outgoing = g_caption_index2;
    SetOptionS(g_caption_labels2[incoming][0], TAG("UTF8"), line1);
    SetOptionS(g_caption_labels2[incoming][1], TAG("UTF8"), line2);
    if (strlen(line2) > 0)
    {
        SetPos(g_caption_labels2[incoming][0], g_caption_x2, g_caption_y2 - 12.0, 0.0, 0);
        SetPos(g_caption_labels2[incoming][1], g_caption_x2, 12.0 + g_caption_y2, 0.0, 0);
    }
    else
    {
        SetPos(g_caption_labels2[incoming][0], g_caption_x2, g_caption_y2, 0.0, 0);
        SetPos(g_caption_labels2[incoming][1], g_caption_x2, g_caption_y2, 0.0, 0);
    }
    AnimColor(g_caption_labels2[incoming][0], 0.7843, 0.7843, 0.7843, target_a, duration, delay, ANIM_FUNC_LINEAR);
    AnimColor(g_caption_labels2[incoming][1], 0.7843, 0.7843, 0.7843, target_a, duration, delay, ANIM_FUNC_LINEAR);
    AnimColor(g_caption_labels2[outgoing][0], 0.7843, 0.7843, 0.7843, 0.0, 0.5 * duration, 0.0, ANIM_FUNC_LINEAR);
    AnimColor(g_caption_labels2[outgoing][1], 0.7843, 0.7843, 0.7843, 0.0, 0.5 * duration, 0.0, ANIM_FUNC_LINEAR);
}

/* The option menus: OPTIONS_*. */
new g_option_groups[15][] = {
    "optmenu1", "optmenu2", "optmenu3", "optmenu_sort", "optmenu4", "optmenu_ps1drv",
    "optmenu_discspd", "optmenu_texmap", "optmenu_usb", "optmenu_usbfav",
    "optmenu_ps1", "optmenu_ps1fav",
    "optmenu_neutrino", "optmenu_neutrino_vmode", "optmenu_neutrino_logo"
};

/* The albums (ALBUM_*): the TEXT of the label of their radio button and its default, their device image. */
new g_album_label_ids[ALBUM_COUNT][] = {
    "msggame_tab_fav", "msggame_tab_recent", "msggame_tab_hdd", "msggame_tab_usb", "msggame_tab_mmce", "",
    "msggame_tab_disc"
};
new g_album_labels[ALBUM_COUNT][] = {"Favorites", "Recent", "Hard Disk", "USB", "MMCE", "PS1", "Disc"};
/*
 * The system runs from a disk image on an MX4SIO (the kernel makes /proc/mx4sio): the MMCE album is that of the
 * MX4SIO then, since the MX4SIO in memory card slot 2 rules out mmceman; mmcegames.sh lists its "mx4sio:" images.
 */
new g_mx4sio;
new g_album_device[ALBUM_COUNT] = {
    DEVICE_HDD, DEVICE_HDD, DEVICE_HDD, DEVICE_USB, DEVICE_MC, DEVICE_DISC, DEVICE_DISC
};
/* The option menu of a game of the hard disk on each album, and of one with a manual. */
new g_album_options[ALBUM_COUNT] = {
    OPTIONS_FAVORITE, OPTIONS_GAME, OPTIONS_GAME, OPTIONS_GAME, OPTIONS_GAME, OPTIONS_GAME, OPTIONS_GAME
};
new g_album_manual_options[ALBUM_COUNT] = {
    OPTIONS_FAVORITE_MANUAL, OPTIONS_MANUAL, OPTIONS_MANUAL, OPTIONS_MANUAL, OPTIONS_MANUAL, OPTIONS_MANUAL,
    OPTIONS_MANUAL
};

/* The recently started games: the album shows RECENT_SHOW of them, the database keeps RECENT_KEEP. */
const RECENT_SHOW = 5;
const RECENT_KEEP = 10;

/* Same as set_caption_pos of misc.inc, for show_caption2. */
set_caption_pos2(Float:x, Float:y)
{
    g_caption_x2 = x;
    g_caption_y2 = y;
}

/* Loads the page of "LINK" link_id, or the built-in top menu with args for "top". */
load_page(link_id[], args[])
{
    if (!strcmp(link_id, "top"))
    {
        xmlLoadStart("$$BUILDIN_TOPMENU$$", _, args, XMLLOAD_MAIN);
    }
    else
    {
        new url[256];
        get_tag_attr("LINK", link_id, "href", url, 256);
        xmlLoadStart(url, _, _, XMLLOAD_MAIN);
    }
    wait_xml_load();
}

/* Same as apply_rot13 of misc.inc. */
apply_rot13_2(text[])
{
    for (new i; text{i}; i++)
    {
        if ('a' <= text{i} <= 'z')
        {
            text{i} = (text{i} - 'a' + 13) % 26 + 'a';
        }
        else if ('A' <= text{i} <= 'Z')
        {
            text{i} = (text{i} - 'A' + 13) % 26 + 'A';
        }
    }
}

/* Same as encode_base64 of misc.inc. */
encode_base64_2(data[], len, out[], out_max)
{
    out_max = out_max * 4;
    new out_len;
    for (new i; i < len; i = i + 3)
    {
        new pad;
        new chunk[1];
        chunk{0} = data{i};
        if (i + 1 < len)
        {
            chunk{1} = data{i + 1};
        }
        else
        {
            pad++;
        }
        if (i + 2 < len)
        {
            chunk{2} = data{i + 2};
        }
        else
        {
            pad++;
        }
        for (new j; j < 4 - pad; j++)
        {
            out{out_len} = get_base64_char2(chunk[0] >> 8 >> (3 - j) * 6 & 0x3F);
            out_len++;
        }
        for (new k; k < pad; k++)
        {
            out{out_len} = '=';
            out_len++;
        }
    }
    return out_len;
}

/* Same as get_base64_char of dom.inc. */
get_base64_char2(value)
{
    if (0 <= value <= 25)
    {
        return value - 0 + 'A';
    }
    if (26 <= value <= 51)
    {
        return value - 26 + 'a';
    }
    if (52 <= value <= 61)
    {
        return value - 52 + '0';
    }
    if (value == 62)
    {
        return '+';
    }
    if (value == 63)
    {
        return '/';
    }
    return 0;
}

/* Same as write_current_channel of sysconf.inc. */
write_current_channel(channel[])
{
    new tries;
    new ret;
    avalDelete("PS1DiscSpeed");
    avalDelete("PS1TextureMapping");
    if (0 == strcmp(channel, "Top"))
    {
        avalSet("ChannelIntoID", "PSBB-GUIDE");
        avalSet("ChannelCategory", "GROUP-TOPMENU");
    }
    avalSet("CurrentCh", channel);
    tries = 0;
    for (; tries < 3; tries++)
    {
        ret = avalWriteFile();
        if (ret >= 0)
        {
            break;
        }
    }
    return ret;
}

new Float:g_screen_w;
new Float:g_screen_h;
public camera_focus; /* the point the camera looks at */
public camera_uptgt; /* unused, but part of the layout */
public focus_glowfly; /* the focus object */
new g_active; /* g_mode_buttons or g_album: the one that takes the pad */
new g_mode_buttons;
new g_album;
new g_default_icon;
new g_broken_icon;
new g_next_link[64]; /* the page to leave for: a "LINK" id or "top" */
new g_next_args[64];
new g_quit;
new g_disc_type; /* CDVD_* */
new g_album_mode; /* ALBUM_* */
new g_album_count;
new g_album_idle; /* the album has stopped moving */
new g_enter_album; /* the focus goes into the album once it is idle */
new g_args[128];
new g_msg[128];
/* Lines of TEXT elements joined into g_msg; g_line3 and g_line4 are also the answers of a notice. */
new g_line1[32];
new g_line2[32];
new g_line3[32];
new g_line4[32];
new g_album_busy = 1; /* the album is moving: circle and triangle wait */
new g_sort_order; /* SORT_* */
new g_sql[128];
new g_ps1_disc_speed; /* DISC_SPEED_* */
new g_ps1_texture_mapping; /* TEXTURE_* */
new g_album_select; /* the selected game, kept across the pages in the aval file; -1 for none */
new g_import_count; /* the import of the games has run this many times */
new g_keep_select = 1; /* the next load of an album selects g_album_select rather than the first game */
new g_game_row; /* the row of the game to start */
new g_game_uri[64]; /* the uri of the selected game: its partition, or the path of a disc image */

main()
{
    init_page();
    while (1 != g_quit)
    {
        handle_messages();
        sleep;
    }
    SetSystemParam(SYS_PADHELP, 0);
    close_db();
    fade_background(0, 0, 600.0);
    load_page(g_next_link, g_next_args);
}

/* Builds the page and restores the album and the game of the last visit. */
init_page()
{
    new value[4];
    start_top_page(0);
    load_common_bg("bg", 1000.0);
    set_background_poor(600.0, 0);
    get_screen_size3(g_screen_w, g_screen_h);
    create_camera();
    link_bg_camera(2.0, 0);
    reset_bg_camera();
    g_next_link = "top";
    g_next_args = "";
    g_quit = 0;
    g_album_count = 0;
    g_import_count = 0;
    g_disc_type = CDVD_NO_DISC;
    g_album_idle = 0;
    g_enter_album = 0;
    sprintf(g_args, "owner = %d", Self());
    {
        new watcher = CreateNull(Self());
        AttachScript(watcher, "media_watcher_main", _, g_args);
    }
    g_sort_order = SORT_NEWEST;
    g_album_mode = ALBUM_RECENT;
    if (0 == avalGetValue("GameAlbumMode", 0, value, 4))
    {
        g_album_mode = atoi(value);
        if (g_album_mode < 0 || g_album_mode >= ALBUM_COUNT)
        {
            g_album_mode = ALBUM_RECENT;
        }
        avalDelete("GameAlbumMode");
    }
    g_album_select = -1;
    if (0 == avalGetValue("GameAlbumCurNo", 0, value, 4))
    {
        g_album_select = atoi(value);
        if (g_album_select < 0)
        {
            g_album_select = -1;
        }
        avalDelete("GameAlbumCurNo");
    }
    g_ps1_disc_speed = DISC_SPEED_STANDARD;
    if (0 == avalGetValue("PS1DiscSpeed", 0, value, 4))
    {
        g_ps1_disc_speed = atoi(value);
        if (DISC_SPEED_STANDARD != g_ps1_disc_speed && DISC_SPEED_FAST != g_ps1_disc_speed)
        {
            g_ps1_disc_speed = DISC_SPEED_STANDARD;
        }
    }
    else
    {
        sprintf(value, "%d", g_ps1_disc_speed);
        avalSet("PS1DiscSpeed", value);
    }
    g_ps1_texture_mapping = TEXTURE_STANDARD;
    if (0 == avalGetValue("PS1TextureMapping", 0, value, 4))
    {
        g_ps1_texture_mapping = atoi(value);
        if (TEXTURE_STANDARD != g_ps1_texture_mapping && TEXTURE_SMOOTH != g_ps1_texture_mapping)
        {
            g_ps1_texture_mapping = TEXTURE_STANDARD;
        }
    }
    else
    {
        sprintf(value, "%d", g_ps1_texture_mapping);
        avalSet("PS1TextureMapping", value);
    }
    g_default_icon = load_icon_texture("default_icon");
    g_broken_icon = load_icon_texture("broken_icon");
    focus_glowfly = create_focus_plane2("focus");
    create_device_image();
    show_device_image(g_album_device[g_album_mode]);
    create_focus_box(0.7625 * g_screen_w, 0.5 * g_screen_h);
    fade_box(0.0, 0.0, 1.0, 1.0, 1.0);
    set_box_focus(focus_glowfly);
    set_box_title("");
    create_captions(0);
    set_caption_pos2(0.546875 * g_screen_w, 0.5 * g_screen_h);
    g_mode_buttons = create_mode_buttons();
    SetPubVar(g_mode_buttons, "select", g_album_mode);
    SetPubVar(g_mode_buttons, "cursor", g_album_mode);
    new enter;
    if (g_album_select < 0)
    {
        enter = 0;
    }
    else
    {
        enter = 1;
    }
    g_active = g_mode_buttons;
    g_album = 0;
    new mode = g_album_mode;
    g_album_mode--; /* differs from the mode, so that change_album reloads the album */
    change_album(mode, 0, enter);
}

close_db()
{
    datClose();
}

/*
 * Handles the messages of one frame: "CHNG" (album) and "FOCS", "PUSH" (_, button) of the radio buttons or of the
 * album, whichever takes the pad; "ITEM" (menu, path, index) of the album; "DISC" (type) of the disc watcher.
 */
handle_messages()
{
    new msg;
    new a;
    new b;
    new c;
    while (RecvMessage(msg, a, b, c))
    {
        if (g_active == g_mode_buttons)
        {
            if (msg == TAG("CHNG"))
            {
                change_album(a, 1, 1);
            }
            if (msg == TAG("FOCS"))
            {
                on_buttons_focus(a);
            }
            if (msg == TAG("PUSH"))
            {
                on_buttons_push(b);
            }
        }
        if (g_active == g_album)
        {
            if (msg == TAG("FOCS"))
            {
                on_album_focus(a);
            }
            if (msg == TAG("PUSH"))
            {
                on_album_push(b);
            }
        }
        if (msg == TAG("ITEM"))
        {
            send_album_item(a, b, c, g_album_count);
        }
        if (msg == TAG("PUSH"))
        {
            on_push(b);
        }
        if (msg == TAG("DISC"))
        {
            on_disc_change(a);
        }
    }
    if (g_active == g_album && g_album_count > 1 && g_album_mode != ALBUM_DISC && g_album_mode != ALBUM_RECENT
            && 0 == g_album_busy)
    {
        new held;
        new pressed;
        PadState(held, pressed, _, _, -1);
        if (pressed & PAD_R1)
        {
            open_letter_jump();
        }
        else if (pressed & PAD_L1)
        {
            quick_jump_prev_letter();
        }
    }
    update_album_info();
    update_buttons_pad_help();
    return 1;
}

/* From the album, gives the pad back to the radio buttons; from the radio buttons, leaves for the top page. */
go_back()
{
    if (g_active == g_album)
    {
        sndSePlay(SE_CANCEL);
        SendMessage(g_album, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
        unfocus_box();
        dim_album();
        sleep;
        sleep;
        g_active = g_mode_buttons;
        light_buttons();
        SendMessage(g_mode_buttons, TAG("FOCS"), TAG("FRST"), 0, 0, 0);
        g_enter_album = 0;
    }
    else
    {
        g_quit = 1;
        g_next_link = "top";
        g_next_args = "channel_id = BNCH-GAME-COLLECTION ;";
        sndSePlay(SE_CANCEL);
        return;
    }
}

/* The cross goes back to the page before. */
on_push(button)
{
    if (button == TAG("RDWN"))
    {
        go_back();
        return;
    }
}

/* Reloads the disc album when the disc changes, leaving it if there is no disc any more. */
on_disc_change(type)
{
    g_disc_type = type;
    if (ALBUM_DISC != g_album_mode)
    {
        return;
    }
    if (g_disc_type <= CDVD_DETECTING)
    {
        if (g_active == g_album)
        {
            go_back();
        }
        g_album_mode = ALBUM_HDD;
        change_album(ALBUM_DISC, 0, 0);
    }
    else
    {
        g_album_mode = ALBUM_HDD;
        change_album(ALBUM_DISC, 1, 1);
    }
}

/* Shows album mode, loading it if it is another one; with enter the focus goes into it. */
change_album(mode, with_se, enter)
{
    if (ALBUM_DISC == mode)
    {
        SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS);
    }
    else
    {
        SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS | PADHELP_TRIANGLE);
    }
    if (with_se)
    {
        sndSePlay(SE_DECIDE);
    }
    send_focus2(focus_glowfly, 0, 0, 0.5, 60.0, 60.0, 150.0, 1, 1);
    SendMessage(g_mode_buttons, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
    dim_buttons();
    SendMessage(g_active, TAG("CHNG"), 0, 0, 0, 0);
    SetPubVar(g_mode_buttons, "disable_selected", 1);
    if (g_album_mode != mode)
    {
        g_album_mode = mode;
        show_device_image(g_album_device[g_album_mode]);
        if (g_album_select < 0 || !g_keep_select)
        {
            g_album_count = load_album(g_album, g_album_mode, 0);
        }
        else
        {
            g_album_count = load_album(g_album, g_album_mode, g_album_select);
        }
        g_keep_select = 0;
        if (enter)
        {
            g_enter_album = 1;
        }
    }
    else if (g_album_count > 0 && enter)
    {
        g_active = g_album;
        focus_box_slot(0);
        SendMessage(g_active, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
        light_album();
        g_enter_album = 1;
    }
    if (g_album_count <= 0)
    {
        g_album_count = 0;
        g_active = g_mode_buttons;
        SendMessage(g_active, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
        light_buttons();
        g_enter_album = 0;
    }
    else if (g_album_count > 0 && !enter)
    {
        SendMessage(g_album, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
        unfocus_box();
        dim_album();
        g_enter_album = 0;
        sleep;
        sleep;
        g_active = g_mode_buttons;
        light_buttons();
        SendMessage(g_mode_buttons, TAG("FOCS"), TAG("FRST"), 0, 0, 0);
    }
    SetPubVar(g_mode_buttons, "disable_selected", 0);
}

/* The focus stays on g_active whichever way (direction, a TAG) the pad leaves it. */
on_buttons_focus(direction)
{
    new value = direction; /* redundant as written */
    direction = value;
    SendMessage(g_active, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
}

/* Triangle on the disc album with a PS1 disc in the drive opens the PS1 settings. */
on_buttons_push(button)
{
    new cursor = GetPubVar(g_mode_buttons, "cursor");
    if (cursor == ALBUM_DISC && button == TAG("RUP"))
    {
        new type = get_cdvd_type2();
        if (CDVD_PS1_CD != type && CDVD_PS1_CDDA != type)
        {
            SendMessage(g_active, TAG("PUSH"), 0, 0, 0, 0);
            return;
        }
        SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
        SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
        sndSePlay(SE_OPEN);
        sndSePlay(SE_WINDOW_OPEN);
        SendMessage(g_active, TAG("PUSH"), TAG("RUP"), 0, 0, 0);
        SendMessage(g_active, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
        send_focus2(focus_glowfly, 0, 0, 0.5, 60.0, 60.0, 150.0, 1, 1);
        if (g_active == g_album)
        {
            unfocus_box();
        }
        SendMessage(g_mode_buttons, TAG("FADE"), 0, 400.0, 0, 0);
        SetPos(g_focus_box, 0.7625 * g_screen_w, 0.5 * g_screen_h, 0.0, 0);
        AnimMoveHermite(g_focus_box, 0.7625 * g_screen_w - 300.0, 0.5 * g_screen_h, 0.0, 750.0, 0.0, ANIM_FUNC_EXPONENT,
                1.0);
        fade_box_footer(0.0, 400.0, 0.7843, 0.7843, 0.7843);
        show_caption2(_, _, 0.0, 400.0, 0.0);
        slide_camera(1);
        wait_ms(floatround(750.0, 0));
        new changed;
        new result;
        for (; ; )
        {
            result = pop_std_menu("optmenu", g_option_groups[OPTIONS_PS1], MENU_SIDE_RIGHT, result - MENU_ITEM);
            if (result == MENU_CLOSED)
            {
                break;
            }
            changed = changed | run_ps1_option(result);
            SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
            SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
        }
        sndSePlay(SE_WINDOW_CLOSE);
        center_camera();
        SetPos(g_focus_box, 0.7625 * g_screen_w - 300.0, 0.5 * g_screen_h, 0.0, 0);
        AnimMoveHermite(g_focus_box, 0.7625 * g_screen_w, 0.5 * g_screen_h, 0.0, 750.0, 0.0, ANIM_FUNC_EXPONENT, 1.0);
        wait_ms(floatround(750.0, 0));
        fade_box_footer(1.0, 400.0, 0.7843, 0.7843, 0.7843);
        SendMessage(g_mode_buttons, TAG("FADE"), 1.0, 400.0, 0, 0);
        if (!changed)
        {
            if (g_album_count > 0)
            {
                dim_album();
            }
            else
            {
                show_album_error(g_album_count);
            }
            dim_buttons();
            if (g_active == g_album)
            {
                focus_box_slot(0);
            }
            SendMessage(g_active, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
        }
        else
        {
            new mode = g_album_mode;
            g_album_mode--; /* differs from the mode, so that change_album reloads the album */
            change_album(mode, 0, 1);
        }
        SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 1);
        SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
        return;
    }
    SendMessage(g_active, TAG("PUSH"), 0, 0, 0, 0);
}

/* Sets the pad help of the radio buttons: triangle also for a PS1 disc. */
update_buttons_pad_help()
{
    if (g_enter_album == 1)
    {
        return;
    }
    new cursor = GetPubVar(g_mode_buttons, "cursor");
    if (g_active == g_mode_buttons)
    {
        if (ALBUM_DISC != cursor)
        {
            switch (g_album_mode)
            {
                case ALBUM_HDD:
                {
                    SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS);
                }
                case ALBUM_DISC:
                {
                    SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS);
                }
                default:
                {
                    SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS);
                }
            }
        }
        else if (cursor == ALBUM_DISC)
        {
            switch (g_album_mode)
            {
                case ALBUM_FAVORITE, ALBUM_RECENT, ALBUM_HDD, ALBUM_USB, ALBUM_MMCE, ALBUM_PS1:
                {
                    switch (get_cdvd_type2())
                    {
                        case CDVD_PS1_CD:
                        {
                            SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS | PADHELP_TRIANGLE);
                        }
                        case CDVD_PS1_CDDA:
                        {
                            SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS | PADHELP_TRIANGLE);
                        }
                        default:
                        {
                            SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS);
                        }
                    }
                }
                case ALBUM_DISC:
                {
                    switch (get_cdvd_type2())
                    {
                        case CDVD_PS1_CD:
                        {
                            SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS | PADHELP_TRIANGLE);
                        }
                        case CDVD_PS1_CDDA:
                        {
                            SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS | PADHELP_TRIANGLE);
                        }
                        default:
                        {
                            SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS);
                        }
                    }
                }
                default:
                {
                    SetPubVar(g_mode_buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS);
                }
            }
        }
        SendMessage(g_active, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
    }
}

/* Creates the album item of index and sends it to the album ("ITEM"). */
send_album_item(menu, path, index, count)
{
    if (IsValidObject(path))
    {
        new item = create_album_item(path, index, count);
        SetOptionF(item, TAG("ZOFS"), -50.0);
        SendMessage(menu, TAG("ITEM"), item, path, 0, 0);
    }
}

/* The focus stays on g_active whichever way (direction, a TAG) the pad leaves it. */
on_album_focus(direction)
{
    new value = direction; /* redundant as written */
    direction = value;
    SendMessage(g_active, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
}

/* Circle starts the selected game (after its notice) or the disc; triangle opens the option menu of the game. */
on_album_push(button)
{
    if (button == TAG("RRGT") && 0 == g_album_busy)
    {
        SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
        SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
        sndSePlay(SE_DECIDE);
        SendMessage(g_active, TAG("PUSH"), TAG("RR"), 0, 0, 0);
        SendMessage(g_active, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
        send_focus2(focus_glowfly, 0, 0, 0.5, 60.0, 60.0, 150.0, 1, 1);
        if (g_active == g_album)
        {
            unfocus_box();
        }
        if (g_album_mode == ALBUM_DISC)
        {
            wait_ms(200);
            err11012();
            boot_disc();
            err11013();
        }
        else
        {
            new title[64] = {0};
            new select = GetPubVar(g_album, "select");
            datGetData(select, COL_TITLE, title, 64);
            if (strlen(title) <= 0)
            {
                get_tag_attr("TEXT", "msggame_execdisc_dataerr1", "value", g_line1, 32);
                get_tag_attr("TEXT", "msggame_execdisc_dataerr2", "value", g_line3, 32);
                sprintf(g_msg, "%s\n%s", g_line1, g_line3);
                show_message(g_msg);
            }
            else
            {
                new notice[64] = {0};
                new mode;
                new size;
                new answer;
                datGetData(select, COL_RESOURCE_PATH, title, 64);
                sprintf(notice, "%s/notice.png", title);
                if (0 == fileLstat(notice, mode, size))
                {
                    get_tag_attr("TEXT", "msggame_notice_play", "value", g_line3, 32);
                    get_tag_attr("TEXT", "msggame_notice_notplay", "value", g_line4, 32);
                    answer = ask_yes_no_notice(notice, g_line3, g_line4);
                }
                if (0 == answer)
                {
                    wait_ms(200);
                    err11012();
                    start_selected_game();
                    err11013();
                }
            }
        }
        if (g_active == g_album)
        {
            focus_box_slot(0);
        }
        SendMessage(g_active, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
        SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 1);
        SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
        return;
    }
    if (button == TAG("RUP") && 0 == g_album_busy)
    {
        if (ALBUM_DISC != g_album_mode)
        {
            SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
            SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
            sndSePlay(SE_OPEN);
            sndSePlay(SE_WINDOW_OPEN);
            SendMessage(g_active, TAG("PUSH"), TAG("RUP"), 0, 0, 0);
            SendMessage(g_active, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
            send_focus2(focus_glowfly, 0, 0, 0.5, 60.0, 60.0, 150.0, 1, 1);
            if (g_active == g_album)
            {
                unfocus_box();
            }
            SendMessage(g_mode_buttons, TAG("FADE"), 0, 400.0, 0, 0);
            SetPos(g_focus_box, 0.7625 * g_screen_w, 0.5 * g_screen_h, 0.0, 0);
            AnimMoveHermite(g_focus_box, 0.7625 * g_screen_w - 300.0, 0.5 * g_screen_h, 0.0, 750.0, 0.0,
                    ANIM_FUNC_EXPONENT, 1.0);
            fade_box_footer(0.0, 400.0, 0.7843, 0.7843, 0.7843);
            slide_camera(1);
            wait_ms(floatround(750.0, 0));
            new options;
            if (select_game())
            {
                if (starts_with(g_game_uri, "ps1:"))
                {
                    options = ALBUM_FAVORITE == g_album_mode ? OPTIONS_PS1_FAV_IMAGE : OPTIONS_PS1_IMAGE;
                }
                else
                {
                    options = ALBUM_FAVORITE == g_album_mode ? OPTIONS_FAVORITE_IMAGE : OPTIONS_IMAGE;
                }
            }
            else
            {
                options = g_album_options[g_album_mode];
                new path[256];
                new select = GetPubVar(g_album, "select");
                path = "";
                datGetData(select, COL_TITLE, path, 256);
                if (strlen(path) > 0)
                {
                    datGetData(select, COL_RESOURCE_PATH, path, 256);
                    append_string(path, "/man.xml", 256);
                    new mode;
                    new size;
                    if (0 == fileLstat(path, mode, size))
                    {
                        options = g_album_manual_options[g_album_mode];
                    }
                }
            }
            new changed;
            new result;
            for (; ; )
            {
                result = pop_std_menu("optmenu", g_option_groups[options], MENU_SIDE_RIGHT, result - MENU_ITEM);
                if (result == MENU_CLOSED)
                {
                    break;
                }
                changed = changed | run_game_option(result);
                if (changed == 1)
                {
                    break;
                }
                SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
                SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
            }
            sndSePlay(SE_WINDOW_CLOSE);
            center_camera();
            SetPos(g_focus_box, 0.7625 * g_screen_w - 300.0, 0.5 * g_screen_h, 0.0, 0);
            AnimMoveHermite(g_focus_box, 0.7625 * g_screen_w, 0.5 * g_screen_h, 0.0, 750.0, 0.0, ANIM_FUNC_EXPONENT,
                    1.0);
            wait_ms(floatround(750.0, 0));
            fade_box_footer(1.0, 400.0, 0.7843, 0.7843, 0.7843);
            SendMessage(g_mode_buttons, TAG("FADE"), 1.0, 400.0, 0, 0);
            if (!changed)
            {
                light_album();
                dim_buttons();
                if (g_active == g_album)
                {
                    focus_box_slot(0);
                }
                SendMessage(g_active, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
            }
            else
            {
                go_back();
                new album_mode = g_album_mode;
                g_album_mode--; /* differs from the mode, so that change_album reloads the album */
                change_album(album_mode, 0, 1);
            }
            SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 1);
            SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
            return;
        }
    }
    SendMessage(g_active, TAG("PUSH"), 0, 0, 0, 0);
}

/* Shows the title, the number and the icons of the selected game in the box when the album stops; sets the pad help. */
update_album_info()
{
    if (g_album_count <= 0 || 0 == g_album)
    {
        return;
    }
    new old_idle = g_album_idle;
    new select = GetPubVar(g_album, "select");
    new idle = GetPubVar(g_album, "idle");
    g_album_idle = idle == 1;
    g_album_select = select;
    if (g_album_idle != old_idle)
    {
        if (g_album_idle)
        {
            new text[256] = {0};
            if (ALBUM_DISC != g_album_mode)
            {
                datGetData(select, COL_TITLE, text, 256);
                if (strlen(text) <= 0)
                {
                    get_tag_attr("TEXT", "msggame_info_corrupted", "value", text, 256);
                    set_box_header(0, text);
                    sprintf(text, "%d/%d", select + 1, g_album_count);
                    set_box_counter(text);
                    set_box_violence_icon("");
                    set_box_copyright("");
                }
                else
                {
                    set_box_header(0, text);
                    sprintf(text, "%d/%d", select + 1, g_album_count);
                    set_box_counter(text);
                    text = "";
                    datGetData(select, COL_VIOLENCE_FLAG, text, 256);
                    if (atoi(text) == 1)
                    {
                        get_tag_attr("IMG", "violence_icon", "src", text, 256);
                        set_box_violence_icon(text);
                    }
                    else
                    {
                        set_box_violence_icon("");
                    }
                    datGetData(select, COL_COPYRIGHT_IMGCOUNT, text, 256);
                    if (atoi(text) == 1)
                    {
                        text = "";
                        datGetData(select, COL_RESOURCE_PATH, text, 256);
                        append_string(text, "/jkt_cp.png", 256);
                        set_box_copyright(text);
                    }
                    else
                    {
                        set_box_copyright("");
                    }
                }
            }
            else
            {
                if (g_disc_type == CDVD_PS1_CD)
                {
                    get_tag_attr("TEXT", "msggame_chtop_ps1disc", "value", text, 256);
                }
                else if (g_disc_type == CDVD_PS1_CDDA)
                {
                    get_tag_attr("TEXT", "msggame_chtop_ps1disc", "value", text, 256);
                }
                else if (g_disc_type == CDVD_PS2_CD)
                {
                    get_tag_attr("TEXT", "msggame_chtop_ps2disc", "value", text, 256);
                }
                else if (g_disc_type == CDVD_PS2_CDDA)
                {
                    get_tag_attr("TEXT", "msggame_chtop_ps2disc", "value", text, 256);
                }
                else if (g_disc_type == CDVD_PS2_DVD)
                {
                    get_tag_attr("TEXT", "msggame_chtop_ps2disc", "value", text, 256);
                }
                set_box_header(0, text);
                set_box_counter("1/1");
            }
            if (g_enter_album)
            {
                g_active = g_album;
                focus_box_slot(0);
                light_album();
                SendMessage(g_album, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
            }
            if (g_active == g_album)
            {
                focus_box_slot(0);
            }
            g_album_busy = 0;
        }
        else
        {
            g_album_busy = 1;
            if (g_active == g_album)
            {
                unfocus_box();
            }
            fade_box(0.0, 200.0, 1.0, 1.0, 1.0);
            set_box_violence_icon("");
            set_box_copyright("");
        }
    }
    if (0 == g_album_busy)
    {
        if (g_album_mode == ALBUM_DISC)
        {
            SetSystemParam(SYS_PADHELP, PADHELP_CIRCLE | PADHELP_CROSS);
        }
        else
        {
            SetSystemParam(SYS_PADHELP, PADHELP_CIRCLE | PADHELP_CROSS | PADHELP_TRIANGLE);
        }
    }
    else
    {
        SetSystemParam(SYS_PADHELP, PADHELP_CROSS);
    }
}

/* Runs the PS1 setting chosen in the menu; returns 0. */
run_ps1_option(result)
{
    result = result - MENU_ITEM;
    new changed;
    switch (result)
    {
        case ITEM_DISC_SPEED:
        {
            changed = choose_disc_speed();
        }
        case ITEM_TEXTURE_MAPPING:
        {
            changed = choose_texture_mapping();
        }
    }
    return changed;
}

/*
 * Runs the option of the game chosen in the menu; returns 1 when the album changed (the game was deleted, or added
 * to or removed from the favorites).
 */
run_game_option(result)
{
    result = result - MENU_ITEM;
    switch (g_album_mode)
    {
        case ALBUM_FAVORITE, ALBUM_RECENT, ALBUM_HDD, ALBUM_USB, ALBUM_MMCE, ALBUM_PS1:
        {
            if (select_game())
            {
                switch (result)
                {
                    case ITEM_IMG_FAVORITE:
                    {
                        return toggle_favorite();
                    }
                    case ITEM_IMG_INFORMATION:
                    {
                        show_information();
                    }
                    case ITEM_IMG_NEUTRINO:
                    {
                        if (!starts_with(g_game_uri, "ps1:"))
                        {
                            edit_neutrino_settings(g_game_uri, 0);
                        }
                    }
                }
                return 0;
            }
            switch (result)
            {
                case ITEM_FAVORITE:
                {
                    return toggle_favorite();
                }
                case ITEM_DELETE:
                {
                    return delete_game();
                }
                case ITEM_INFORMATION:
                {
                    show_information();
                }
                case ITEM_MANUAL:
                {
                    show_manual();
                }
            }
        }
    }
    return 0;
}

/* Asks for the texture mapping of the PS1 driver and saves it in the aval file as PS1TextureMapping. */
choose_texture_mapping()
{
    new result;
    result = pop_std_menu("optmenu", g_option_groups[OPTIONS_TEXTURE_MAPPING], MENU_SIDE_RIGHT, g_ps1_texture_mapping);
    if (result == MENU_CLOSED)
    {
    }
    else
    {
        new value[4];
        switch (result - MENU_ITEM)
        {
            case TEXTURE_STANDARD:
            {
                g_ps1_texture_mapping = TEXTURE_STANDARD;
                sprintf(value, "%d", g_ps1_texture_mapping);
                avalSet("PS1TextureMapping", value);
            }
            case TEXTURE_SMOOTH:
            {
                g_ps1_texture_mapping = TEXTURE_SMOOTH;
                sprintf(value, "%d", g_ps1_texture_mapping);
                avalSet("PS1TextureMapping", value);
            }
        }
    }
    return;
}

/* Asks for the disc speed of the PS1 driver and saves it in the aval file as PS1DiscSpeed. */
choose_disc_speed()
{
    new result;
    result = pop_std_menu("optmenu", g_option_groups[OPTIONS_DISC_SPEED], MENU_SIDE_RIGHT, g_ps1_disc_speed);
    if (result == MENU_CLOSED)
    {
    }
    else
    {
        new value[4];
        switch (result - MENU_ITEM)
        {
            case DISC_SPEED_STANDARD:
            {
                g_ps1_disc_speed = DISC_SPEED_STANDARD;
                sprintf(value, "%d", g_ps1_disc_speed);
                avalSet("PS1DiscSpeed", value);
            }
            case DISC_SPEED_FAST:
            {
                g_ps1_disc_speed = DISC_SPEED_FAST;
                sprintf(value, "%d", g_ps1_disc_speed);
                avalSet("PS1DiscSpeed", value);
            }
        }
    }
    return;
}

/* Shows the manual (man.xml) of the selected game with the help page. */
show_manual()
{
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
    new path[256];
    new select = GetPubVar(g_album, "select");
    datGetData(select, COL_RESOURCE_PATH, path, 256);
    append_string(path, "/man.xml", 256);
    new mode;
    new size;
    if (0 == fileLstat(path, mode, size))
    {
        new args[260];
        snprintf(args, 260, "url=%s", path);
        xmlLoadStart("../help/help.xml", _, args, XMLLOAD_MODAL);
        wait_xml_load();
    }
    else
    {
    }
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 1);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
}

/* Shows the information page (infomenu) of the selected game, which it finds by its rowid. */
show_information()
{
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
    new args[128];
    new url[128];
    new rowid[16];
    datGetData(GetPubVar(g_album, "select"), COL_ROWID, rowid, 16);
    sprintf(args, "select = %s", rowid); /* the rowid: the albums are not the list of Sony's page */
    get_tag_attr("LINK", "infomenu", "href", url, 128);
    xmlLoadStart(url, _, args, XMLLOAD_MODAL);
    wait_xml_load();
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 1);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
}

/* Deletes the selected game with game_dialog; returns its result, 1 if it was deleted. */
delete_game()
{
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
    new dialog = CreateNull(Disp2D(0));
    SetPos(dialog, 320.0, 224.0, 0.0, 0);
    new select = GetPubVar(g_album, "select");
    new title[64];
    datGetData(select, COL_TITLE, title, 64);
    new partition[64];
    datGetData(select, COL_URI, partition, 64);
    sprintf(g_args, "url = %s ; title = %s", partition, title);
    AttachScript(dialog, "delete_main", "game_dialog", g_args);
    SetPubVar(dialog, "focus", focus_glowfly);
    while (SCRIPT_FINISHED != ScriptState(dialog))
    {
        sleep;
    }
    new result = GetPubVar(dialog, "result");
    Destroy(dialog);
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 1);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
    return result;
}

/* Runs the query sql and waits for it; returns 1 if it ran. */
exec_sql(sql[])
{
    if (0 != datSQLExec(sql))
    {
        return 0;
    }
    wait_database();
    return 1;
}

/* Runs the query of format fmt for the uri of the selected game (g_game_uri); returns 1 if it ran. */
exec_game_sql(fmt[])
{
    new sql[256];
    sprintf(sql, fmt, g_game_uri);
    return exec_sql(sql);
}

/* Whether str starts with prefix. */
starts_with(str[], prefix[])
{
    for (new i = 0; prefix{i}; i++)
    {
        if (str{i} != prefix{i})
        {
            return 0;
        }
    }
    return 1;
}

/*
 * Whether uri is that of a disc image rather than of a partition of the hard disk: the uris that our daemons write
 * for USB storage (usb0:, usb:), the exFAT partition of the hard disk (ata0:, ata:, atabd), memory card emulators
 * (mmce), the MX4SIO (mx4sio:), HD Loader partitions (hdl:) and PS1 images (ps1:).
 */
is_image_uri(uri[])
{
    return starts_with(uri, "usb0") || starts_with(uri, "usb:") || starts_with(uri, "ata0") || starts_with(uri, "ata:")
            || starts_with(uri, "atab") || starts_with(uri, "mmce") || starts_with(uri, "mx4sio")
            || starts_with(uri, "hdl:") || starts_with(uri, "ps1:");
}

/*
 * Lists the album again (other queries have replaced its rows), reads the uri of the selected game into g_game_uri
 * and returns 1 if it is a disc image.
 */
select_game()
{
    exec_sql(g_sql);
    datGetData(GetPubVar(g_album, "select"), COL_URI, g_game_uri, 64);
    return is_image_uri(g_game_uri);
}

/*
 * Adds the selected game to the favorites (an ATTR_FAVORITE row with its uri, which the scan of bn leaves alone and
 * the deletion of the game removes with it), or on the favorites removes it, and shows the result; returns 1, the
 * album to be loaded again on the same game.
 */
toggle_favorite()
{
    new text[32];
    select_game();
    SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
    g_keep_select = 1;
    if (!exec_game_sql("delete from sce_game where content_attr = 1 and uri = '%s'"))
    {
        get_tag_attr("TEXT", "msggame_fav_fail", "value", text, 32);
    }
    else if (ALBUM_FAVORITE == g_album_mode)
    {
        get_tag_attr("TEXT", "msggame_fav_remove_complete", "value", text, 32);
    }
    else if (!exec_game_sql("insert into sce_game (uri,content_attr) values('%s',1)"))
    {
        get_tag_attr("TEXT", "msggame_fav_fail", "value", text, 32);
    }
    else
    {
        get_tag_attr("TEXT", "msggame_fav_add_complete", "value", text, 32);
    }
    exec_sql(g_sql);
    show_message(text);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 1);
    return 1;
}

/*
 * Starts the selected game: records it as the last started (an ATTR_RECENT row, RECENT_KEEP of them kept, in the
 * order of their rowid), then reboots into it, a disc image through our launcher.
 */
start_selected_game()
{
    new image = select_game();
    g_game_row = GetPubVar(g_album, "select");
    if (exec_game_sql("delete from sce_game where content_attr = 3 and uri = '%s'"))
    {
        exec_game_sql("insert into sce_game (uri,content_attr) values('%s',3)");
        exec_sql("delete from sce_game where content_attr = 3 and rowid not in (select rowid from sce_game where content_attr = 3 order by rowid desc limit 10)");
    }
    exec_sql(g_sql);
    if (ALBUM_RECENT == g_album_mode)
    {
        /* the game is the first of the album now */
        g_game_row = 0;
        g_album_select = 0;
    }
    if (image)
    {
        return boot_image_game();
    }
    return boot_selected_game();
}

/* The partition of our launcher, which boots the disc images with Neutrino (PS2) or its PS1 loader. */
new g_launcher_partition[] = "pfs:/PP.LAUNCHER";

/* Loads Neutrino config bitfield for uri (or NCFG_GLOBAL_URI), then restores g_sql. */
load_neutrino_cfg(uri[])
{
    new sql[256];
    new val[16];
    new cfg = 0;
    sprintf(sql, "select * from sce_game where content_attr = %d and uri = '%s'", ATTR_NEUTRINO_CFG, uri);
    if (exec_sql(sql) && datGetNum() > 0)
    {
        datGetData(0, COL_CONTENT_TYPE, val, 16);
        cfg = atoi(val);
    }
    exec_sql(g_sql);
    return cfg;
}

/* Saves Neutrino config bitfield for uri (deletes row when 0), then restores g_sql. */
save_neutrino_cfg(uri[], cfg)
{
    new sql[256];
    sprintf(sql, "delete from sce_game where content_attr = %d and uri = '%s'", ATTR_NEUTRINO_CFG, uri);
    exec_sql(sql);
    if (0 != cfg)
    {
        sprintf(sql, "insert into sce_game (uri,content_type,content_attr) values('%s',%d,%d)",
                uri, cfg, ATTR_NEUTRINO_CFG);
        exec_sql(sql);
    }
    exec_sql(g_sql);
}

/* Opens the per-game or global Neutrino settings menu for uri. */
edit_neutrino_settings(uri[], is_global)
{
    new saved_uri[64];
    new saved_global = g_ncfg_global;
    copy_string(saved_uri, g_ncfg_uri, 64);
    copy_string(g_ncfg_uri, uri, 64);
    g_ncfg_global = is_global;
    g_ncfg_def_val = load_neutrino_cfg(NCFG_GLOBAL_URI);
    g_ncfg_val = is_global ? g_ncfg_def_val : load_neutrino_cfg(g_ncfg_uri);

    new sel = 0;
    for (; ; )
    {
        new r = pop_std_menu("optmenu", g_option_groups[OPTIONS_NEUTRINO], MENU_SIDE_RIGHT, sel);
        if (r == MENU_CLOSED)
        {
            break;
        }
        sel = r - MENU_ITEM;
        if (sel == 0)
        {
            new cur = (g_ncfg_val >> NCFG_GSM_SHIFT) & NCFG_GSM_MASK;
            new vr = pop_std_menu("optmenu", g_option_groups[OPTIONS_NEUTRINO_VMODE], MENU_SIDE_RIGHT, cur);
            if (vr != MENU_CLOSED)
            {
                new nv = vr - MENU_ITEM;
                if (is_global && nv == 0)
                {
                    nv = 1;
                }
                g_ncfg_val = (g_ncfg_val & ~(NCFG_GSM_MASK << NCFG_GSM_SHIFT)) | ((nv & NCFG_GSM_MASK) << NCFG_GSM_SHIFT);
                save_neutrino_cfg(g_ncfg_uri, g_ncfg_val);
            }
        }
        else if (sel >= 1 && sel <= 5)
        {
            new bit = NCFG_M0;
            if (sel == 2) bit = NCFG_M2;
            else if (sel == 3) bit = NCFG_M3;
            else if (sel == 4) bit = NCFG_M5;
            else if (sel == 5) bit = NCFG_M7;
            if (!is_global && 0 == (g_ncfg_val & NCFG_COMPAT_CUSTOM))
            {
                g_ncfg_val = (g_ncfg_val & ~NCFG_COMPAT_MASK) | (g_ncfg_def_val & NCFG_COMPAT_MASK) | NCFG_COMPAT_CUSTOM;
            }
            g_ncfg_val = g_ncfg_val ^ bit;
            save_neutrino_cfg(g_ncfg_uri, g_ncfg_val);
        }
        else if (sel == 6)
        {
            new cur = (g_ncfg_val >> NCFG_LOGO_SHIFT) & NCFG_LOGO_MASK;
            new lr = pop_std_menu("optmenu", g_option_groups[OPTIONS_NEUTRINO_LOGO], MENU_SIDE_RIGHT, cur);
            if (lr != MENU_CLOSED)
            {
                new nl = lr - MENU_ITEM;
                if (is_global && nl == 0)
                {
                    nl = 1;
                }
                g_ncfg_val = (g_ncfg_val & ~(NCFG_LOGO_MASK << NCFG_LOGO_SHIFT)) | ((nl & NCFG_LOGO_MASK) << NCFG_LOGO_SHIFT);
                save_neutrino_cfg(g_ncfg_uri, g_ncfg_val);
            }
        }
        else if (sel == 7)
        {
            g_ncfg_val = 0;
            save_neutrino_cfg(g_ncfg_uri, 0);
            sndSePlay(SE_DECIDE);
        }
        else if (sel == 8 && !is_global)
        {
            new cur_val = g_ncfg_val;
            edit_neutrino_settings(NCFG_GLOBAL_URI, 1);
            copy_string(g_ncfg_uri, uri, 64);
            g_ncfg_global = 0;
            g_ncfg_def_val = load_neutrino_cfg(NCFG_GLOBAL_URI);
            g_ncfg_val = cur_val;
        }
    }
    copy_string(g_ncfg_uri, saved_uri, 64);
    g_ncfg_global = saved_global;
}

/* Maps a game title to group 0..25 ('A'..'Z') or 26 ('#'), skipping leading spaces and [TAG] prefixes. */
title_letter_group(title[])
{
    new i = 0;
    while (title{i} == ' ' || title{i} == '\t')
    {
        i++;
    }
    if (title{i} == '[')
    {
        new j = i + 1;
        while (title{j} && title{j} != ']')
        {
            j++;
        }
        if (title{j} == ']')
        {
            i = j + 1;
            while (title{i} == ' ' || title{i} == '\t')
            {
                i++;
            }
        }
    }
    new c = title{i};
    if (c >= 'a' && c <= 'z')
    {
        c = c - ('a' - 'A');
    }
    if (c >= 'A' && c <= 'Z')
    {
        return c - 'A';
    }
    return 26;
}

/* Builds first_row[0..26] for the current album query. */
build_letter_index(first_row[27])
{
    new i;
    new title[64];
    for (i = 0; i < 27; i++)
    {
        first_row[i] = -1;
    }
    for (i = 0; i < g_album_count; i++)
    {
        title = "";
        datGetData(i, COL_TITLE, title, 64);
        new g = title_letter_group(title);
        if (first_row[g] < 0)
        {
            first_row[g] = i;
        }
    }
}

/* L1 quick jump: steps to the first game of the previous populated letter group (wrapping around). */
quick_jump_prev_letter()
{
    new first_row[27];
    build_letter_index(first_row);
    new cur_sel = GetPubVar(g_album, "select");
    new title[64];
    title = "";
    datGetData(cur_sel, COL_TITLE, title, 64);
    new cur_g = title_letter_group(title);
    new g = cur_g;
    for (new step = 0; step < 27; step++)
    {
        g = (g + 26) % 27;
        if (first_row[g] >= 0)
        {
            SendMessage(g_album, TAG("SLCT"), first_row[g], 0, 0, 0);
            sndSePlay(SE_CURSOR);
            return;
        }
    }
}

/* Draws one cell of the A-Z overlay. */
draw_letter_cell(lbl, group, selected, has_items)
{
    new text[4];
    new ch = group < 26 ? 'A' + group : '#';
    if (selected)
    {
        sprintf(text, "[%c]", ch);
        SetColor(lbl, 1.0, 1.0, 1.0, 1.0);
    }
    else
    {
        sprintf(text, "%c", ch);
        if (has_items)
        {
            SetColor(lbl, 0.75, 0.85, 0.98, 1.0);
        }
        else
        {
            SetColor(lbl, 0.35, 0.40, 0.48, 1.0);
        }
    }
    SetOptionS(lbl, TAG("UTF8"), text);
}

/* R1 alphabetical jump overlay (A-Z, # in 9x3 grid). */
open_letter_jump()
{
    new first_row[27];
    build_letter_index(first_row);
    new cur_sel = GetPubVar(g_album, "select");
    new title[64];
    title = "";
    datGetData(cur_sel, COL_TITLE, title, 64);
    new cursor = title_letter_group(title);
    if (first_row[cursor] < 0)
    {
        for (new i = 0; i < 27; i++)
        {
            if (first_row[i] >= 0)
            {
                cursor = i;
                break;
            }
        }
    }

    SendMessage(g_album, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
    sndSePlay(SE_OPEN);

    new backdrop = CreatePlane(Disp2D(0));
    SetPos(backdrop, 0.5 * g_screen_w, 0.5 * g_screen_h, 0.0, 0);
    SetLocalScale(backdrop, 320.0, 170.0, 1.0);
    SetColor(backdrop, 0.04, 0.08, 0.16, 0.88);
    SetOptionI(backdrop, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(backdrop, TAG("ZOFS"), -2.0);

    new heading = CreateLabel(Disp2D(0));
    SetPos(heading, 0.5 * g_screen_w, 0.5 * g_screen_h - 66.0, 0.0, 0);
    SetColor(heading, 0.902, 0.902, 0.215, 1.0);
    SetOptionI(heading, TAG("FONT"), FontID(0));
    SetOptionI(heading, TAG("FSIZ"), 18);
    SetOptionI(heading, TAG("ZSRT"), ZSORT_OVERLAY);
    SetOptionF(heading, TAG("ZOFS"), 1.0);
    SetOptionI(heading, TAG("HALN"), ALIGN_CENTER);
    SetOptionI(heading, TAG("VALN"), ALIGN_CENTER);
    SetOptionS(heading, TAG("UTF8"), "A - Z");

    new labels[27];
    new Float:base_x = 0.5 * g_screen_w - 120.0;
    new Float:base_y = 0.5 * g_screen_h - 28.0;
    for (new g = 0; g < 27; g++)
    {
        new lbl = CreateLabel(Disp2D(0));
        SetPos(lbl, base_x + 30.0 * float(g % 9), base_y + 32.0 * float(g / 9), 0.0, 0);
        SetOptionI(lbl, TAG("FONT"), FontID(0));
        SetOptionI(lbl, TAG("FSIZ"), 16);
        SetOptionI(lbl, TAG("ZSRT"), ZSORT_OVERLAY);
        SetOptionF(lbl, TAG("ZOFS"), 1.0);
        SetOptionI(lbl, TAG("HALN"), ALIGN_CENTER);
        SetOptionI(lbl, TAG("VALN"), ALIGN_CENTER);
        draw_letter_cell(lbl, g, g == cursor, first_row[g] >= 0);
        labels[g] = lbl;
    }

    new held;
    new pressed;
    new repeated;
    sleep;
    for (; ; )
    {
        PadState(held, pressed, _, repeated, -1);
        new prev = cursor;
        if (pressed & (PAD_LEFT | PAD_L1) || repeated & PAD_LEFT)
        {
            for (new step = 0; step < 27; step++)
            {
                new cand = (cursor + 26 - step) % 27;
                if (first_row[cand] >= 0)
                {
                    cursor = cand;
                    break;
                }
            }
        }
        else if (pressed & (PAD_RIGHT | PAD_R1) || repeated & PAD_RIGHT)
        {
            for (new step = 1; step <= 27; step++)
            {
                new cand = (cursor + step) % 27;
                if (first_row[cand] >= 0)
                {
                    cursor = cand;
                    break;
                }
            }
        }
        else if (pressed & PAD_UP || repeated & PAD_UP)
        {
            new cand = (cursor + 27 - 9) % 27;
            for (new step = 0; step < 27; step++)
            {
                new probe = (cand + 27 - step) % 27;
                if (first_row[probe] >= 0)
                {
                    cursor = probe;
                    break;
                }
            }
        }
        else if (pressed & PAD_DOWN || repeated & PAD_DOWN)
        {
            new cand = (cursor + 9) % 27;
            for (new step = 0; step < 27; step++)
            {
                new probe = (cand + step) % 27;
                if (first_row[probe] >= 0)
                {
                    cursor = probe;
                    break;
                }
            }
        }
        else if (pressed & PAD_CIRCLE)
        {
            if (first_row[cursor] >= 0)
            {
                SendMessage(g_album, TAG("SLCT"), first_row[cursor], 0, 0, 0);
                sndSePlay(SE_DECIDE);
            }
            break;
        }
        else if (pressed & PAD_CROSS)
        {
            sndSePlay(SE_CANCEL);
            break;
        }
        if (cursor != prev)
        {
            draw_letter_cell(labels[prev], prev, 0, first_row[prev] >= 0);
            draw_letter_cell(labels[cursor], cursor, 1, first_row[cursor] >= 0);
            sndSePlay(SE_CURSOR);
        }
        sleep;
    }

    for (new g = 0; g < 27; g++)
    {
        Destroy(labels[g]);
    }
    Destroy(heading);
    Destroy(backdrop);
    do
    {
        sleep;
        PadState(held, _, _, _, -1);
    }
    while (held & (PAD_CIRCLE | PAD_CROSS));
    SendMessage(g_album, TAG("FOCS"), TAG("RTRN"), 0, 0, 0);
}

/*
 * Reboots into the disc image g_game_uri with our launcher: "BootHddApp hdd0:PP.LAUNCHER:<BOOT2> <arguments>",
 * which the MBR passes on to it. A PS2 image goes to Neutrino from pfs1:/neutrino with the device of the image (-bsd)
 * and the image (-dvd), plus per-game/global Neutrino settings (-gc=, -gsm=, -logo, and -bsdfs=hdl for HDL);
 * a PS1 image goes with its path (the uri without "ps1:"), and -480p when progressive.
 */
boot_image_game()
{
    new args[9][BOOT_ARG_MAX / 4 + 1];
    new boot[64];
    new count;
    new progressive = 1 == scnfGetVideo();
    args[0] = "BootHddApp";
    if (starts_with(g_game_uri, "ps1:"))
    {
        new i;
        for (i = 0; g_game_uri{i + 4}; i++)
        {
            args[2]{i} = g_game_uri{i + 4};
        }
        count = 3;
        if (progressive)
        {
            args[count++] = "-480p";
        }
    }
    else
    {
        new def_cfg = load_neutrino_cfg(NCFG_GLOBAL_URI);
        new game_cfg = load_neutrino_cfg(g_game_uri);
        new compat = (game_cfg & NCFG_COMPAT_CUSTOM) ? (game_cfg & NCFG_COMPAT_MASK) : (def_cfg & NCFG_COMPAT_MASK);
        new gsm = (game_cfg >> NCFG_GSM_SHIFT) & NCFG_GSM_MASK;
        if (0 == gsm)
        {
            gsm = (def_cfg >> NCFG_GSM_SHIFT) & NCFG_GSM_MASK;
        }
        new logo = (game_cfg >> NCFG_LOGO_SHIFT) & NCFG_LOGO_MASK;
        if (0 == logo)
        {
            logo = (def_cfg >> NCFG_LOGO_SHIFT) & NCFG_LOGO_MASK;
        }

        args[2] = "-cwd=pfs1:/neutrino";
        if (starts_with(g_game_uri, "mmce"))
        {
            args[3] = "-bsd=mmce";
        }
        else if (starts_with(g_game_uri, "mx4sio"))
        {
            args[3] = "-bsd=mx4sio";
        }
        else if (starts_with(g_game_uri, "hdl:") || starts_with(g_game_uri, "ata0") || starts_with(g_game_uri, "ata:")
                || starts_with(g_game_uri, "atab"))
        {
            args[3] = "-bsd=ata";
        }
        else
        {
            args[3] = "-bsd=usb";
        }
        sprintf(args[4], "-dvd=%s", g_game_uri);
        count = 5;
        if (starts_with(g_game_uri, "hdl:") && count < 9)
        {
            args[count++] = "-bsdfs=hdl";
        }
        if (0 != compat && count < 9)
        {
            new gc[16];
            new p = 4;
            gc = "-gc=";
            if (compat & NCFG_M0) gc{p++} = '0';
            if (compat & NCFG_M2) gc{p++} = '2';
            if (compat & NCFG_M3) gc{p++} = '3';
            if (compat & NCFG_M5) gc{p++} = '5';
            if (compat & NCFG_M7) gc{p++} = '7';
            gc{p} = 0;
            copy_string(args[count++], gc, BOOT_ARG_MAX / 4 + 1);
        }
        if (gsm >= 2 && gsm <= 6 && count < 9)
        {
            switch (gsm)
            {
                case 2: args[count++] = "-gsm=fp1";
                case 3: args[count++] = "-gsm=fp2";
                case 4: args[count++] = "-gsm=1080ix1";
                case 5: args[count++] = "-gsm=1080ix2";
                case 6: args[count++] = "-gsm=1080ix3";
            }
        }
        if (2 == logo && count < 9)
        {
            args[count++] = "-logo";
        }
    }
    /* the BOOT2 of the launcher, as Sony boots a partition; this also unmounts it */
    err10026(g_launcher_partition, args[1], boot);
    SetSystemParam(SYS_PADHELP, 0);
    get_tag_attr("TEXT", "msggame_warn_wait", "value", g_line1, 32);
    get_tag_attr("TEXT", "msggame_warn_wait2", "value", g_line2, 32);
    get_tag_attr("TEXT", "msggame_warn_console_power", "value", g_line3, 32);
    sprintf(g_msg, "%s%s\n\n%s", g_line1, g_line2, g_line3);
    show_moment(g_msg, 5000);
    save_album_state();
    write_current_channel("Game");
    return boot_native(args, count);
}

/*
 * Creates the radio buttons of the albums, labeled with their TEXT of the page (the lang packs of ReNavi add them)
 * or the English default.
 */
create_mode_buttons()
{
    new buttons;
    buttons = CreateNull(Disp2D(0));
    new labels[ALBUM_COUNT][32];
    new st_mode, st_size;
    g_mx4sio = 0 == fileLstat("file:/proc/mx4sio", st_mode, st_size);
    for (new i = 0; i < ALBUM_COUNT; i++)
    {
        if (ALBUM_MMCE == i && g_mx4sio)
        {
            copy_string(labels[i], "MX4SIO", 32);
            continue;
        }
        if (g_album_label_ids[i][0])
        {
            get_tag_attr("TEXT", g_album_label_ids[i], "value", labels[i], 32);
        }
        if (0 == labels[i][0])
        {
            copy_string(labels[i], g_album_labels[i], 32);
        }
    }
    new count = ALBUM_COUNT;
    /* a closer interval than Sony's 0.08 of the screen height, for the seven buttons */
    sprintf(g_args, "btn0 = %s ; btn1 = %s ; btn2 = %s ; btn3 = %s ; btn4 = %s ; btn5 = %s ; btn6 = %s ; interval = 38",
            labels[0], labels[1], labels[2], labels[3], labels[4], labels[5], labels[6]);
    AttachScript(buttons, _, "radio_button_v", g_args);
    new Float:y = 0.5 - 0.5 * (0.08 * float(count - 1));
    SetPos(buttons, 0.14 * g_screen_w, g_screen_h * y, 0.0, 0);
    SetColor(buttons, 0.215, 0.708, 0.999, 0.0);
    SetOptionI(buttons, TAG("ZSRT"), ZSORT_OVERLAY);
    SetPubVar(buttons, "manager", Self());
    SetPubVar(buttons, "focus", focus_glowfly);
    SetPubVar(buttons, "padhelp", PADHELP_CIRCLE | PADHELP_CROSS);
    SetPubVar(buttons, "disable_selected", 0);
    SetPubVar(buttons, "se_decide", -1);
    return buttons;
}

/* Creates the album: a general_menu of count items on the curve of get_node_x/y/z, item select in front. */
create_album(count, select)
{
    new album;
    album = CreateNull(Self());
    new Float:x;
    new Float:y;
    new Float:z;
    map_screen_point(x, y, z, 0.7625 * g_screen_w, 0.5 * g_screen_h, Parent(0));
    SetPos(album, x, y, z, 0);
    AttachScript(album, "general_menu", "general_menu");
    SetPubVar(album, "manager", Self());
    SetPubVar(album, "focus", focus_glowfly);
    SetPubVar(album, "pad_enable", PAD_CROSS);
    SendMessage(album, TAG("INUM"), count, 0, 0, 0);
    SendMessage(album, TAG("CLRW"), 1, 1, 0, 0);
    SendMessage(album, TAG("PADL"), 0, 0, 1, -1);
    SendMessage(album, TAG("MGIN"), 1, 7, 0, 0);
    SendMessage(album, TAG("MODE"), MENU_TYPE_PAGE, SCROLL_ALONG_CURVE, 0, 0);
    SendMessage(album, TAG("ANIM"), 250.0, 0, ANIM_FUNC_EXPONENT, 0);
    SendMessage(album, TAG("REPT"), 50.01, 83.34, 0, 0);
    SendMessage(album, TAG("SLCT"), select, 0, 0, 0);
    for (new node; node < 9; node++)
    {
        SendMessage(album, TAG("NPOS"), node, get_node_x(node - 1), get_node_y(node - 1), get_node_z(node - 1));
    }
    if (0 == count)
    {
        SetSystemParam(SYS_PADHELP, PADHELP_CROSS);
    }
    return album;
}

/* Replaces album with the one of mode, item select selected; returns its number of items, negative on an error. */
load_album(&album, mode, select)
{
    SetSystemParam(SYS_PADHELP, 0);
    if (g_active == album)
    {
        unfocus_box();
    }
    fade_box(0.0, 1000.0, 1.0, 1.0, 1.0);
    if (album)
    {
        SendMessage(album, TAG("FADE"), 0, 1000.0, 0, 0);
    }
    if (album)
    {
        SendMessage(album, TAG("FOCS"), TAG("FOUT"), 0, 0, 0);
    }
    if (ALBUM_DISC != g_album_mode)
    {
        /* the old album fades out for 1 s before it is destroyed; with no old album there is nothing to wait for */
        if (album)
        {
            AnimTimerManager(Self(), 1000.0, 0.0, ANIM_FUNC_LINEAR);
        }
        /* fades out any caption on screen at the same time */
        new text[64];
        get_tag_attr("TEXT", "msggame_reading_data", "value", text, 64);
        show_caption2(text, _, 1.0, 400.0, 0.0);
        SetSystemParam(SYS_PADHELP, 0);
    }
    else
    {
        show_caption2(_, _, 0.0, 400.0, 0.0);
    }
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 0);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 0);
    new count = query_album(mode);
    SetSystemParam(SYS_ENABLE_NAVIMENU, 1);
    SetSystemParam(SYS_ALERT_ILLEGAL_DISC, 1);
    /* "reading data" stays only while the games are read */
    show_caption2(_, _, 0.0, 400.0, 0.0);
    while (ANIM_DONE != AnimGetState(Self(), ANIM_TIMER))
    {
        sleep;
    }
    if (album)
    {
        Destroy(album);
    }
    album = 0;
    if (count > 0)
    {
        if (select >= count)
        {
            select = count - 1;
        }
        album = create_album(count, select);
    }
    else if (0 == count)
    {
        wait_ms(200);
        show_album_error(count);
    }
    else
    {
        wait_ms(200);
    }
    return count;
}

/* Creates the album item of game index, with its jacket image (jkt_001.png) or the default or broken icon. */
create_album_item(path, index, count)
{
    new item = CreatePlane(path);
    AttachScript(item, "album_item", "album_item");
    if (ALBUM_DISC != g_album_mode)
    {
        SetPubVar(item, "pad_enable", PAD_CIRCLE | PAD_TRIANGLE);
    }
    else
    {
        SetPubVar(item, "pad_enable", PAD_CIRCLE);
    }
    SetOptionI(item, TAG("FDEG"), 1);
    SetColor(item, 1.0, 1.0, 1.0, 0.0);
    if (index >= 0 && index < count)
    {
        if (ALBUM_DISC != g_album_mode)
        {
            new icon_path[256];
            new title[256];
            new jackets[16];
            datGetData(index, COL_IMAGE_COUNT, jackets, 16);
            jackets = "1";
            datGetData(index, COL_RESOURCE_PATH, icon_path, 256);
            datGetData(index, COL_TITLE, title, 256);
            if (strlen(title) <= 0)
            {
                SendMessage(item, TAG("TEX"), g_broken_icon, 1.0, 0, 0);
            }
            else if (atoi(jackets) >= 1 && atoi(jackets) <= 999)
            {
                /* no stat here: it mounts the partition on the main thread at every step of the album. The default
                   icon is kept for a game without a jacket, where the decoding fails. */
                append_string(icon_path, "/jkt_001.png", 256);
                SendMessage(item, TAG("TEX"), g_default_icon, 1.0, 1, 0);
                SendMessageStr(item, TAG("DCDE"), icon_path);
            }
            else
            {
                SendMessage(item, TAG("TEX"), g_default_icon, 1.0, 0, 0);
            }
        }
        else
        {
            SendMessage(item, TAG("TEX"), g_default_icon, 1.0, 0, 0);
        }
    }
    return item;
}

/* Shows why the album is empty (count 0) or could not be read. */
show_album_error(count)
{
    new line1[32] = {0};
    new line2[32] = {0};
    if (ALBUM_DISC != g_album_mode)
    {
        if (0 == count)
        {
            get_tag_attr("TEXT", "msggame_error_nodata", "value", line1, 32);
        }
        else if (count < 0)
        {
            get_tag_attr("TEXT", "msggame_exechdd_fail_broken", "value", line1, 32);
        }
    }
    else if (CDVD_NO_DISC == g_disc_type)
    {
        get_tag_attr("TEXT", "msggame_error_nodisc", "value", line1, 32);
    }
    else if (g_disc_type == CDVD_DETECTING)
    {
        get_tag_attr("TEXT", "msggame_reading_disc", "value", line1, 32);
    }
    else
    {
        get_tag_attr("TEXT", "msggame_error_notplaydisc", "value", line1, 32);
    }
    set_caption_pos2(0.546875 * g_screen_w, 0.5 * g_screen_h);
    if (strlen(line2) > 0)
    {
        show_caption2(line1, line2, 1.0, 400.0, 0.0);
    }
    else
    {
        show_caption2(line1, _, 1.0, 400.0, 0.0);
    }
    return 1;
}

/*
 * Sets g_sql to the query of the games of album mode, by title (the recently started by the order they were started
 * in), with their rowid after the columns (COL_ROWID).
 */
set_album_query(mode)
{
    switch (mode)
    {
        case ALBUM_FAVORITE:
        {
            g_sql = "select *, rowid from sce_game where content_attr in (0, 2, 4, 5, 6, 7) and uri in (select uri from sce_game where content_attr = 1) order by lower(title)";
        }
        case ALBUM_RECENT:
        {
            g_sql = "select a.*, a.rowid from sce_game a, sce_game b where b.content_attr = 3 and a.uri = b.uri and a.content_attr in (0, 2, 4, 5, 6, 7) order by b.rowid desc limit 5";
        }
        case ALBUM_USB:
        {
            g_sql = "select *, rowid from sce_game where content_attr = 2 order by lower(title)";
        }
        case ALBUM_MMCE:
        {
            g_sql = "select *, rowid from sce_game where content_attr = 4 order by lower(title)";
        }
        case ALBUM_PS1:
        {
            g_sql = "select *, rowid from sce_game where content_attr = 6 order by lower(title)";
        }
        default:
        {
            /* without the row bn's own scan makes for an HDL partition (no PFS: "Corrupt Data"), shown as hdl: */
            g_sql = "select *, rowid from sce_game where content_attr in (0, 5, 7) and not (content_attr = 0 and 'hdl:' || substr(uri, 6, 64) in (select uri from sce_game where content_attr = 5)) order by lower(title)";
        }
    }
}

/*
 * Lists the games of album mode: for the albums of the database runs the import of the games (cross cancels it the
 * first time) and queries the game database, adding the row of the sort order if it is missing; for the disc album
 * checks for a PlayStation disc. Returns the number of games, -1 if the import was cancelled.
 */
query_album(mode)
{
    new status;
    switch (mode)
    {
        case ALBUM_FAVORITE, ALBUM_RECENT, ALBUM_HDD, ALBUM_USB, ALBUM_MMCE, ALBUM_PS1:
        {
            if (0 == g_import_count)
            {
                SetSystemParam(SYS_PADHELP, PADHELP_CROSS);
                sleep;
                datClose();
                err10027();
                while (IMPORT_DONE != err10028())
                {
                    new held;
                    new pressed;
                    PadState(held, pressed, _, _, -1);
                    if (held & PAD_CROSS)
                    {
                        SendMessage(Self(), TAG("PUSH"), 0, TAG("RDWN"), 0, 0);
                        err10033();
                        for (; ; )
                        {
                            new state;
                            state = err10028();
                            if (IMPORT_DONE == state || state == IMPORT_CANCELLED)
                            {
                                break;
                            }
                            sleep;
                        }
                        return -1;
                    }
                    sleep;
                }
                g_import_count++;
                SetSystemParam(SYS_PADHELP, 0);
                sleep;
            }
            else
            {
                datClose();
                err10027();
                while (IMPORT_DONE != err10028())
                {
                    sleep;
                }
            }
            status = datOpen(DAT_DATABASE, g_db_name, DAT_ORDER_MTIME_DESC);
            if (0 != status)
            {
                return 0;
            }
            status = wait_database();
            if (status < 0)
            {
                return 0;
            }
            sprintf(g_sql, "select * from sce_game where content_attr = %d", ATTR_SETTINGS);
            status = datSQLExec(g_sql);
            if (0 != status)
            {
                return 0;
            }
            status = wait_database();
            if (status < 0)
            {
                return 0;
            }
            if (datGetNum() <= 0)
            {
                sprintf(g_sql,
                        "insert into sce_game values(%d,%d,%d,'%s','%s','%s','%s','%s','%s','%s','%s','%s',%d,%d,'%s','%s',%d,%d,%d,%d,%d,%d,'%s',%d,'%s','%s','%s',%d,%d,%d,%d)",
                        0, 0, 0, "", "", "", "", "", "", "", "", "", 512, 0, "", "", 0, 0, 0, 0, 0, 0, "", 0, "", "",
                        "", 0, g_sort_order, 0, ATTR_SETTINGS);
                status = datSQLExec(g_sql);
                if (0 != status)
                {
                    return 0;
                }
                status = wait_database();
                if (status < 0)
                {
                    return 0;
                }
            }
            else
            {
                datGetData(0, COL_CONTENT_TYPE, g_sql, 128);
                g_sort_order = atoi(g_sql);
                if (g_sort_order < 0 || g_sort_order > 1)
                {
                    g_sort_order = SORT_NEWEST;
                }
            }
            set_album_query(mode);
            status = datSQLExec(g_sql);
            if (0 != status)
            {
                return 0;
            }
            status = wait_database();
            if (status < 0)
            {
                return 0;
            }
            status = datGetNum();
            if (status < 0)
            {
                status = 0;
            }
            return status;
        }
        case ALBUM_DISC:
        {
            g_disc_type = get_cdvd_type2();
            if (g_disc_type == CDVD_PS1_CD)
            {
                return 1;
            }
            if (g_disc_type == CDVD_PS1_CDDA)
            {
                return 1;
            }
            if (g_disc_type == CDVD_PS2_CD)
            {
                return 1;
            }
            if (g_disc_type == CDVD_PS2_CDDA)
            {
                return 1;
            }
            if (g_disc_type == CDVD_PS2_DVD)
            {
                return 1;
            }
            return 0;
        }
    }
    return 0;
}

/* Lights the radio buttons: blue and opaque. */
light_buttons()
{
    if (!g_mode_buttons)
    {
        return;
    }
    SendMessage(g_mode_buttons, TAG("FCOL"), 0.215, 0.708, 0.999, 0);
    SendMessage(g_mode_buttons, TAG("FADE"), 1.0, 400.0, 0, 0);
}

/* Dims the radio buttons: grey and half transparent. */
dim_buttons()
{
    if (!g_mode_buttons)
    {
        return;
    }
    SendMessage(g_mode_buttons, TAG("FCOL"), 0.7843, 0.7843, 0.7843, 0);
    SendMessage(g_mode_buttons, TAG("FADE"), 0.5, 400.0, 0, 0);
}

/* Lights the album and the box. */
light_album()
{
    fade_box(1.0, 400.0, 1.0, 1.0, 1.0);
    fade_box_header(1.0, 400.0, 0.215, 0.708, 0.999);
    if (!g_album)
    {
        return;
    }
    SendMessage(g_album, TAG("FADE"), 1.0, 400.0, 0, 0);
}

/* Dims the album and the box to a quarter of their alpha. */
dim_album()
{
    fade_box(0.25, 400.0, 1.0, 1.0, 1.0);
    fade_box_header(1.0, 400.0, 1.0, 1.0, 1.0);
    if (!g_album)
    {
        return;
    }
    SendMessage(g_album, TAG("FADE"), 0.25, 400.0, 0, 0);
}

/* Moves the camera to the left (dir 0) or to the right for a menu. */
slide_camera(dir)
{
    if (0 == dir)
    {
        AnimMoveHermite(Camera(0), -280.0, 0.0, 0.0, 750.0, 0.0, ANIM_FUNC_EXPONENT, 1.0);
        AnimMoveHermite(camera_focus, -280.0, 0.0, -100.0, 750.0, 0.0, ANIM_FUNC_EXPONENT, 1.0);
    }
    else
    {
        AnimMoveHermite(Camera(0), 300.0, 0.0, 0.0, 750.0, 0.0, ANIM_FUNC_EXPONENT, 1.0);
        AnimMoveHermite(camera_focus, 300.0, 0.0, -100.0, 750.0, 0.0, ANIM_FUNC_EXPONENT, 1.0);
    }
}

/* Moves the camera back to the center. */
center_camera()
{
    AnimMoveHermite(Camera(0), 0.0, 0.0, 0.0, 750.0, 0.0, ANIM_FUNC_EXPONENT, 1.0);
    AnimMoveHermite(camera_focus, 0.0, 0.0, -100.0, 750.0, 0.0, ANIM_FUNC_EXPONENT, 1.0);
}

/* Points the camera at a new camera_focus and attaches camera_main, which keeps it there. */
create_camera()
{
    new camera = Camera(0);
    camera_focus = CreateNull(Self());
    camera_uptgt = CreateNull(Self());
    SetPos(camera_focus, 0.0, 0.0, -100.0, 0);
    SetPos(camera_uptgt, 0.0, 0.0 + 1000.0, 0.0, 0);
    SetPos(camera, 0.0, 0.0, 0.0, 0);
    LookAt(camera, camera_focus, 0.0, 0.0, 0.0, 0, 0.0, 0.0, 0.0);
    AttachScript(Camera(0), "camera_main");
    SetPubVar(Camera(0), "camera_focus", camera_focus);
}

/* The script of the camera of the page: it keeps looking at camera_focus. */
public camera_main()
{
    for (; ; )
    {
        LookAt(Self(), camera_focus, 0.0, 0.0, 0.0, 0, 0.0, 0.0, 0.0);
        sleep;
    }
}

/* Same as get_cdvd_type of string.inc. */
get_cdvd_type2()
{
    new type = GetSystemParam(SYS_CDVD_TYPE);
    switch (type)
    {
        case CDVD_NO_DISC:
        {
            return type;
        }
        case CDVD_DETECTING:
        {
            return type;
        }
        case CDVD_DETECTING_CD:
        {
            return CDVD_DETECTING;
        }
        case CDVD_DETECTING_DVD:
        {
            return CDVD_DETECTING;
        }
        case CDVD_DETECTING_DVD_DL:
        {
            return CDVD_DETECTING;
        }
        case CDVD_PS1_CD:
        {
            return type;
        }
        case CDVD_PS1_CDDA:
        {
            return type;
        }
        case CDVD_PS2_CD:
        {
            return type;
        }
        case CDVD_PS2_CDDA:
        {
            return type;
        }
        case CDVD_PS2_DVD:
        {
            return type;
        }
    }
    return CDVD_ILLEGAL;
}

/* Runs on a child of the page (argument "owner"): sends "DISC" (type) to it when the disc type changes. */
public media_watcher_main()
{
    new owner;
    new arg[16];
    if (GetArg("owner", arg, 16))
    {
        owner = atoi(arg);
    }
    new old_type = get_cdvd_type2();
    for (; ; )
    {
        new type = get_cdvd_type2();
        if (type != old_type)
        {
            SendMessage(owner, TAG("DISC"), type, 0, 0, 0);
            old_type = type;
        }
        wait_ms(500);
    }
    return;
}

/* Decodes the image of IMG id and keeps its texture; returns it, 0 on failure. */
load_icon_texture(id[])
{
    new url[256];
    get_tag_attr("IMG", id, "src", url, 256);
    start_image_decode2(url);
    if (IMG_DONE != finish_image_decode())
    {
        return 0;
    }
    new texture = imgTexID();
    imgKeepTex(texture);
    return texture;
}

/* Returns the x of node of the album curve, the selected item being node 0: a parabola, -80 * (node / 2)^2. */
Float:get_node_x(node)
{
    new Float:t = 0.5 * float(node);
    return 80.0 * (-t * t);
}

/* Returns the y of node of the album curve: 0. */
Float:get_node_y(node)
{
    new n = node;
    return 0.0 * n;
}

/* Returns the z of node of the album curve: -400 per node, -380 per node before the selected one. */
Float:get_node_z(node)
{
    new Float:n = float(node);
    if (n < 0)
    {
        return 380.0 * -n;
    }
    return 400.0 * -n;
}

/* Returns the result of a push of item index in an option menu: circle chooses it, cross goes back. */
handle_menu_push(manager, side, &mode, index, button, title[], group[], id[])
{
    new unused; /* takes the parameters the function does not use */
    new buffer[64];
    unused = manager;
    unused = side;
    unused = mode;
    unused = index;
    unused = 64;
    copy_string(buffer, group, unused);
    copy_string(buffer, title, unused);
    copy_string(buffer, id, unused);
    if (button == TAG("RRGT"))
    {
        return index + MENU_ITEM;
    }
    if (button == TAG("RDWN"))
    {
        return MENU_BACK;
    }
    return MENU_REOPEN;
}

/* Returns the number of items an option menu has besides those of its MENUGROUP. */
count_extra_items(side, result, mode, title[], group[], id[], &selected)
{
    new unused; /* takes the parameters the function does not use */
    unused = side;
    unused = result;
    unused = mode;
    unused = selected;
    unused = 64;
    copy_string(g_msg, title, unused);
    copy_string(g_msg, id, unused);
    if (0 == strcmp(group, "optmenu_neutrino"))
    {
        if (g_ncfg_global)
        {
            get_tag_attr("TEXT", "msggame_ncfg_global", "value", title, 64);
            return 0;
        }
        return 1;
    }
    return 0;
}

/* Appends ": <value>" to Neutrino option menu labels and supplies the extra Global Defaults item. */
fill_menu_item(side, mode, index, group[], label[])
{
    new unused;
    unused = side;
    unused = mode;
    if (0 == strcmp(group, "optmenu_neutrino"))
    {
        new val[32];
        new on_lbl[16];
        new off_lbl[16];
        new def_lbl[16];
        get_tag_attr("TEXT", "msggame_ncfg_on", "value", on_lbl, 16);
        get_tag_attr("TEXT", "msggame_ncfg_off", "value", off_lbl, 16);
        get_tag_attr("TEXT", "msggame_ncfg_default", "value", def_lbl, 16);
        if (index == 0)
        {
            new gsm = (g_ncfg_val >> NCFG_GSM_SHIFT) & NCFG_GSM_MASK;
            if (0 == gsm)
            {
                copy_string(val, g_ncfg_global ? off_lbl : def_lbl, 32);
            }
            else if (1 == gsm)
            {
                copy_string(val, off_lbl, 32);
            }
            else if (2 == gsm)
            {
                val = "240p/288p";
            }
            else if (3 == gsm)
            {
                val = "480p/576p";
            }
            else if (4 == gsm)
            {
                val = "1080i 1x";
            }
            else if (5 == gsm)
            {
                val = "1080i 2x";
            }
            else
            {
                val = "1080i 3x";
            }
            append_string(label, ": ", 64);
            append_string(label, val, 64);
        }
        else if (index >= 1 && index <= 5)
        {
            new bit = NCFG_M0;
            if (index == 2) bit = NCFG_M2;
            else if (index == 3) bit = NCFG_M3;
            else if (index == 4) bit = NCFG_M5;
            else if (index == 5) bit = NCFG_M7;
            if (!g_ncfg_global && 0 == (g_ncfg_val & NCFG_COMPAT_CUSTOM))
            {
                copy_string(val, def_lbl, 32);
            }
            else
            {
                copy_string(val, (g_ncfg_val & bit) ? on_lbl : off_lbl, 32);
            }
            append_string(label, ": ", 64);
            append_string(label, val, 64);
        }
        else if (index == 6)
        {
            new logo = (g_ncfg_val >> NCFG_LOGO_SHIFT) & NCFG_LOGO_MASK;
            if (0 == logo)
            {
                copy_string(val, g_ncfg_global ? off_lbl : def_lbl, 32);
            }
            else if (1 == logo)
            {
                copy_string(val, off_lbl, 32);
            }
            else
            {
                copy_string(val, on_lbl, 32);
            }
            append_string(label, ": ", 64);
            append_string(label, val, 64);
        }
        else if (index == 8)
        {
            get_tag_attr("TEXT", "msggame_ncfg_global", "value", label, 64);
        }
    }
}

/* Reboots into the PlayStation or PlayStation 2 disc in the drive; returns -1 if there is none. */
boot_disc()
{
    g_disc_type = get_cdvd_type2();
    switch (g_disc_type)
    {
        case CDVD_PS1_CD:
        {
            boot_ps1_disc();
        }
        case CDVD_PS1_CDDA:
        {
            boot_ps1_disc();
        }
        case CDVD_PS2_CD:
        {
            boot_ps2_disc();
        }
        case CDVD_PS2_CDDA:
        {
            boot_ps2_disc();
        }
        case CDVD_PS2_DVD:
        {
            boot_ps2_disc();
        }
        default:
        {
            return -1;
        }
    }
    return 0;
}

/* Reboots into the PlayStation disc in the drive, with the disc speed and texture mapping settings. */
boot_ps1_disc()
{
    new plain[4][32];
    new encoded[4][64];
    new texture_mapping;
    new disc_speed;
    new len;
    new cipher[256];
    new i;
    new value[4];
    err10032();
    disc_speed = DISC_SPEED_STANDARD;
    if (0 == avalGetValue("PS1DiscSpeed", 0, value, 4))
    {
        disc_speed = atoi(value);
        if (DISC_SPEED_STANDARD != disc_speed && DISC_SPEED_FAST != disc_speed)
        {
            disc_speed = DISC_SPEED_STANDARD;
        }
    }
    texture_mapping = TEXTURE_STANDARD;
    if (0 == avalGetValue("PS1TextureMapping", 0, value, 4))
    {
        texture_mapping = atoi(value);
        if (TEXTURE_STANDARD != texture_mapping && TEXTURE_SMOOTH != texture_mapping)
        {
            texture_mapping = TEXTURE_STANDARD;
        }
    }
    if (disc_speed == DISC_SPEED_FAST)
    {
        disc_speed = 1;
    }
    else
    {
        disc_speed = 0;
    }
    if (texture_mapping == TEXTURE_SMOOTH)
    {
        texture_mapping = 0x10;
    }
    else
    {
        texture_mapping = 0;
    }
    sprintf(plain[1], "Opt%08x", texture_mapping | disc_speed);
    plain[2] = "BootPs1Cd";
    if (0 != err10002(plain[3]))
    {
        g_disc_type = get_cdvd_type2();
        switch (g_disc_type)
        {
            case CDVD_NO_DISC:
            {
                get_tag_attr("TEXT", "msggame_error_nodisc", "value", g_line1, 32);
                sprintf(g_msg, "%s", g_line1);
                show_message(g_msg);
            }
        }
        return -1;
    }
    SetSystemParam(SYS_PADHELP, 0);
    get_tag_attr("TEXT", "msggame_warn_wait", "value", g_line1, 32);
    get_tag_attr("TEXT", "msggame_warn_wait2", "value", g_line2, 32);
    get_tag_attr("TEXT", "msggame_warn_console_power", "value", g_line3, 32);
    get_tag_attr("TEXT", "msggame_warn_console_disctray", "value", g_line4, 32);
    sprintf(g_msg, "%s%s\n\n%s\n%s", g_line1, g_line2, g_line3, g_line4);
    show_moment(g_msg, 5000);
    err10019(plain[0]);
    encode_base64_2(plain[0], 16, encoded[0], 64);
    err10020();
    new count;
    if (strlen(plain[3]) <= 0)
    {
        count = 3;
    }
    else
    {
        count = 4;
    }
    encoded[1] = "";
    encoded[2] = "";
    encoded[3] = "";
    i = 1;
    for (; i < count; i++)
    {
        len = err10021(plain[i], cipher);
        encode_base64_2(cipher, len, encoded[i], 64);
        apply_rot13_2(encoded[i]);
    }
    switch (count)
    {
        case 3:
        {
            err10022(0, encoded[0]);
            err10022(1, encoded[1]);
            err10022(2, encoded[2]);
        }
        case 4:
        {
            err10022(0, encoded[0]);
            err10022(1, encoded[1]);
            err10022(2, encoded[2]);
            err10022(3, encoded[3]);
        }
    }
    save_album_state();
    write_current_channel("Game");
    err10023(count);
    return 0;
}

/* Reboots into the PlayStation 2 disc in the drive. */
boot_ps2_disc()
{
    new plain[4][32];
    new encoded[4][64];
    new option;
    new len;
    new cipher[256];
    new i;
    new result = -1;
    err10032();
    switch (GetSystemParam(SYS_AUTO_DIAG))
    {
        case 0:
        {
            option = 0x500;
        }
        case 1:
        {
            option = 0x400;
        }
    }
    sprintf(plain[1], "Opt%08x", option);
    g_disc_type = get_cdvd_type2();
    switch (g_disc_type)
    {
        case CDVD_NO_DISC:
        {
            get_tag_attr("TEXT", "msggame_error_nodisc", "value", g_line1, 32);
            sprintf(g_msg, "%s", g_line1);
            show_message(g_msg);
            return -1;
        }
        case CDVD_DETECTING:
        {
            get_tag_attr("TEXT", "msggame_detecting_disc1", "value", g_line1, 32);
            get_tag_attr("TEXT", "msggame_detecting_disc2", "value", g_line3, 32);
            get_tag_attr("TEXT", "msggame_detecting_disc3", "value", g_line4, 32);
            sprintf(g_msg, "%s\n%s\n%s", g_line1, g_line3, g_line4);
            show_message(g_msg);
            return -1;
        }
        case CDVD_PS2_CD:
        {
            plain[2] = "BootPs2Cd";
            result = err10003(plain[3]);
        }
        case CDVD_PS2_CDDA:
        {
            plain[2] = "BootPs2Cd";
            result = err10003(plain[3]);
        }
        case CDVD_PS2_DVD:
        {
            plain[2] = "BootPs2Dvd";
            result = err10004(plain[3]);
        }
        default:
        {
            get_tag_attr("TEXT", "msggame_error_notplaydisc", "value", g_line1, 32);
            sprintf(g_msg, "%s", g_line1);
            show_message(g_msg);
            return -1;
        }
    }
    if (result < 0)
    {
        g_disc_type = get_cdvd_type2();
        switch (g_disc_type)
        {
            case CDVD_NO_DISC:
            {
                get_tag_attr("TEXT", "msggame_error_nodisc", "value", g_line1, 32);
                sprintf(g_msg, "%s", g_line1);
                show_message(g_msg);
                return -1;
            }
            case CDVD_DETECTING:
            {
                get_tag_attr("TEXT", "msggame_detecting_disc1", "value", g_line1, 32);
                get_tag_attr("TEXT", "msggame_detecting_disc2", "value", g_line3, 32);
                get_tag_attr("TEXT", "msggame_detecting_disc3", "value", g_line4, 32);
                sprintf(g_msg, "%s\n%s\n%s", g_line1, g_line3, g_line4);
                show_message(g_msg);
                return -1;
            }
            case CDVD_PS2_CD:
            {
                if (0 != err10034())
                {
                    get_tag_attr("TEXT", "msggame_error_notplaydisc", "value", g_line1, 32);
                    sprintf(g_msg, "%s", g_line1);
                    show_message(g_msg);
                    return -1;
                }
            }
            case CDVD_PS2_CDDA:
            {
            }
            case CDVD_PS2_DVD:
            {
            }
            default:
            {
                get_tag_attr("TEXT", "msggame_error_notplaydisc", "value", g_line1, 32);
                sprintf(g_msg, "%s", g_line1);
                show_message(g_msg);
                return -1;
            }
        }
        get_tag_attr("TEXT", "msggame_execdisc_loadingfail", "value", g_line1, 32);
        sprintf(g_msg, "%s", g_line1);
        show_message(g_msg);
        return -1;
    }
    SetSystemParam(SYS_PADHELP, 0);
    get_tag_attr("TEXT", "msggame_warn_wait", "value", g_line1, 32);
    get_tag_attr("TEXT", "msggame_warn_wait2", "value", g_line2, 32);
    get_tag_attr("TEXT", "msggame_warn_console_power", "value", g_line3, 32);
    get_tag_attr("TEXT", "msggame_warn_console_disctray", "value", g_line4, 32);
    sprintf(g_msg, "%s%s\n\n%s\n%s", g_line1, g_line2, g_line3, g_line4);
    show_moment(g_msg, 5000);
    err10024(plain[3], plain[3]);
    err10019(plain[0]);
    encode_base64_2(plain[0], 16, encoded[0], 64);
    err10020();
    new count = 4;
    i = 1;
    for (; i < count; i++)
    {
        len = err10021(plain[i], cipher);
        encode_base64_2(cipher, len, encoded[i], 64);
        apply_rot13_2(encoded[i]);
    }
    err10022(0, encoded[0]);
    err10022(1, encoded[1]);
    err10022(2, encoded[2]);
    err10022(3, encoded[3]);
    save_album_state();
    write_current_channel("Game");
    err10023(count);
    return 0;
}

/*
 * Reboots into the PlayStation 2 disc in the drive for the game installed with the boot path path, after
 * checking that the disc boots boot; returns a negative value if it cannot.
 */
boot_game_disc(path[], boot[])
{
    new plain[4][32];
    new encoded[4][64];
    new len;
    new cipher[256];
    new i;
    new result = -1;
    sprintf(plain[3], path);
    g_disc_type = get_cdvd_type2();
    switch (g_disc_type)
    {
        case CDVD_NO_DISC:
        {
            get_tag_attr("TEXT", "msggame_exechdd_disc", "value", g_line1, 32);
            get_tag_attr("TEXT", "msggame_execdisc_insertdisc", "value", g_line3, 32);
            sprintf(g_msg, "%s\n%s", g_line1, g_line3);
            show_message(g_msg);
            return -1;
        }
        case CDVD_DETECTING:
        {
            get_tag_attr("TEXT", "msggame_detecting_disc1", "value", g_line1, 32);
            get_tag_attr("TEXT", "msggame_detecting_disc2", "value", g_line3, 32);
            get_tag_attr("TEXT", "msggame_detecting_disc3", "value", g_line4, 32);
            sprintf(g_msg, "%s\n%s\n%s", g_line1, g_line3, g_line4);
            show_message(g_msg);
            return -1;
        }
        case CDVD_PS2_CD:
        {
            plain[1] = "BootPs2Cd";
            result = err10003(plain[2]);
        }
        case CDVD_PS2_CDDA:
        {
            plain[1] = "BootPs2Cd";
            result = err10003(plain[2]);
        }
        case CDVD_PS2_DVD:
        {
            plain[1] = "BootPs2Dvd";
            result = err10004(plain[2]);
        }
        default:
        {
            get_tag_attr("TEXT", "msggame_execdisc_wrongdisc", "value", g_line1, 32);
            sprintf(g_msg, "%s", g_line1);
            show_message(g_msg);
            return -1;
        }
    }
    g_disc_type = get_cdvd_type2();
    switch (g_disc_type)
    {
        case CDVD_NO_DISC:
        {
            get_tag_attr("TEXT", "msggame_exechdd_disc", "value", g_line1, 32);
            get_tag_attr("TEXT", "msggame_execdisc_insertdisc", "value", g_line3, 32);
            sprintf(g_msg, "%s\n%s", g_line1, g_line3);
            show_message(g_msg);
            return -1;
        }
        case CDVD_DETECTING:
        {
            get_tag_attr("TEXT", "msggame_detecting_disc1", "value", g_line1, 32);
            get_tag_attr("TEXT", "msggame_detecting_disc2", "value", g_line3, 32);
            get_tag_attr("TEXT", "msggame_detecting_disc3", "value", g_line4, 32);
            sprintf(g_msg, "%s\n%s\n%s", g_line1, g_line3, g_line4);
            show_message(g_msg);
            return -1;
        }
        case CDVD_PS2_CD:
        {
            if (result < 0)
            {
                if (0 != err10034())
                {
                    get_tag_attr("TEXT", "msggame_execdisc_wrongdisc", "value", g_line1, 32);
                    sprintf(g_msg, "%s", g_line1);
                    show_message(g_msg);
                    return -1;
                }
                get_tag_attr("TEXT", "msggame_execdisc_loadingfail", "value", g_line1, 32);
                sprintf(g_msg, "%s", g_line1);
                show_message(g_msg);
                return -1;
            }
        }
        case CDVD_PS2_CDDA:
        {
            if (result < 0)
            {
                get_tag_attr("TEXT", "msggame_execdisc_loadingfail", "value", g_line1, 32);
                sprintf(g_msg, "%s", g_line1);
                show_message(g_msg);
                return -1;
            }
        }
        case CDVD_PS2_DVD:
        {
            if (result < 0)
            {
                get_tag_attr("TEXT", "msggame_execdisc_loadingfail", "value", g_line1, 32);
                sprintf(g_msg, "%s", g_line1);
                show_message(g_msg);
                return -1;
            }
        }
        default:
        {
            get_tag_attr("TEXT", "msggame_execdisc_wrongdisc", "value", g_line1, 32);
            sprintf(g_msg, "%s", g_line1);
            show_message(g_msg);
            return -1;
        }
    }
    result = err10025(plain[2], boot);
    if (result < 0)
    {
        get_tag_attr("TEXT", "msggame_execdisc_wrongdisc", "value", g_line1, 32);
        sprintf(g_msg, "%s", g_line1);
        show_message(g_msg);
        return -4;
    }
    SetSystemParam(SYS_PADHELP, 0);
    get_tag_attr("TEXT", "msggame_warn_wait", "value", g_line1, 32);
    get_tag_attr("TEXT", "msggame_warn_wait2", "value", g_line2, 32);
    get_tag_attr("TEXT", "msggame_warn_console_power", "value", g_line3, 32);
    get_tag_attr("TEXT", "msggame_warn_console_disctray", "value", g_line4, 32);
    sprintf(g_msg, "%s%s\n\n%s\n%s", g_line1, g_line2, g_line3, g_line4);
    show_moment(g_msg, 5000);
    err10024(plain[2], plain[2]);
    err10019(plain[0]);
    encode_base64_2(plain[0], 16, encoded[0], 64);
    err10020();
    new count = 4;
    i = 1;
    for (; i < count; i++)
    {
        len = err10021(plain[i], cipher);
        encode_base64_2(cipher, len, encoded[i], 64);
        apply_rot13_2(encoded[i]);
    }
    err10022(0, encoded[0]);
    err10022(1, encoded[1]);
    err10022(2, encoded[2]);
    err10022(3, encoded[3]);
    save_album_state();
    write_current_channel("Game");
    err10023(count);
    return 0;
}

/* Starts what the SYSTEM.CNF of the partition of the selected game boots; returns a negative value if it cannot. */
boot_selected_game()
{
    new plain[3][32];
    new encoded[3][64];
    new partition[64];
    new buffer[64];
    new len;
    new i;
    new type;
    new select = g_game_row;
    datGetData(select, COL_INSTALL_DATE, buffer, 64);
    datGetData(select, COL_URI, partition, 64);
    type = err10026(partition, plain[2], buffer);
    if (type < 0)
    {
        get_tag_attr("TEXT", "msggame_execdisc_dataerr1", "value", g_line1, 32);
        get_tag_attr("TEXT", "msggame_execdisc_dataerr2", "value", g_line3, 32);
        sprintf(g_msg, "%s\n%s", g_line1, g_line3);
        show_message(g_msg);
        return -1;
    }
    switch (type)
    {
        case BOOT2_CDROM:
        {
            return boot_game_disc(plain[2], buffer);
        }
        case BOOT2_PFS:
        {
            plain[1] = "BootHddApp";
        }
        case BOOT2_PATINFO:
        {
            plain[1] = "BootHddApp";
        }
        case BOOT2_NOBOOT:
        {
            get_tag_attr("TEXT", "msggame_execdisc_nostart", "value", g_line1, 32);
            sprintf(g_msg, "%s", g_line1);
            show_message(g_msg);
            return -1;
        }
        default:
        {
            return -2;
        }
    }
    SetSystemParam(SYS_PADHELP, 0);
    get_tag_attr("TEXT", "msggame_warn_wait", "value", g_line1, 32);
    get_tag_attr("TEXT", "msggame_warn_wait2", "value", g_line2, 32);
    get_tag_attr("TEXT", "msggame_warn_console_power", "value", g_line3, 32);
    sprintf(g_msg, "%s%s\n\n%s", g_line1, g_line2, g_line3);
    show_moment(g_msg, 5000);
    err10019(plain[0]);
    encode_base64_2(plain[0], 16, encoded[0], 64);
    err10020();
    new count = 3;
    i = 1;
    for (; i < count; i++)
    {
        len = err10021(plain[i], buffer);
        encode_base64_2(buffer, len, encoded[i], 64);
        apply_rot13_2(encoded[i]);
    }
    err10022(0, encoded[0]);
    err10022(1, encoded[1]);
    err10022(2, encoded[2]);
    save_album_state();
    write_current_channel("Game");
    err10023(count);
    return 0;
}

/* Shows msg in a dialog and waits until it is closed. */
show_message(msg[])
{
    sprintf(g_args, "msg=%s", msg);
    new dialog = CreateNull(Disp2D(0));
    SetPos(dialog, 320.0, 224.0, 0.0, 0);
    SetOptionI(dialog, TAG("ZSRT"), ZSORT_OVERLAY);
    AttachScript(dialog, _, "confirm_d", g_args);
    SetPubVar(dialog, "manager", Self());
    SetPubVar(dialog, "focus", focus_glowfly);
    while (SCRIPT_FINISHED != ScriptState(dialog))
    {
        sleep;
    }
    Destroy(dialog);
}

/* Shows msg for life ms. */
show_moment(msg[], life)
{
    sprintf(g_args, "msg=%s", msg);
    new dialog = CreateNull(Disp2D(0));
    SetPos(dialog, 320.0, 224.0, 0.0, 0);
    AttachScript(dialog, _, "confirm_moment", g_args);
    SetPubVar(dialog, "manager", Self());
    SetPubVar(dialog, "focus", focus_glowfly);
    SetPubVar(dialog, "life", life);
    while (SCRIPT_FINISHED != ScriptState(dialog))
    {
        sleep;
    }
}

/* Asks with the dialog confirm_yesno2, msg being the image of the notice; returns 0 for yes, 1 for no or cross. */
ask_yes_no_notice(msg[], yes[], no[])
{
    new dialog = CreateNull(Disp2D(0));
    SetPos(dialog, 320.0, 224.0, 0.0, 0);
    sprintf(g_args, "msg=%s;yes=%s;no=%s", msg, yes, no);
    AttachScript(dialog, _, "confirm_yesno2", g_args);
    SetPubVar(dialog, "manager", Self());
    SetPubVar(dialog, "focus", focus_glowfly);
    SetPubVar(dialog, "select", 0);
    while (SCRIPT_FINISHED != ScriptState(dialog))
    {
        sleep;
    }
    new answer = GetPubVar(dialog, "select");
    Destroy(dialog);
    switch (answer)
    {
        case -1:
        {
            answer = 1;
        }
        case 0:
        {
            answer = 0;
        }
        case 1:
        {
            answer = 1;
        }
    }
    return answer;
}

/* Records the album and the selected game in the aval file for the next visit. */
save_album_state()
{
    new value[4];
    sprintf(value, "%d", g_album_mode);
    avalSet("GameAlbumMode", value);
    sprintf(value, "%d", g_album_select);
    avalSet("GameAlbumCurNo", value);
}
