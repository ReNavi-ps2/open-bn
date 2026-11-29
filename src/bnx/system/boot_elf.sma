/*
 * /opt0/bn/script/system/boot_elf.bnx: Small 2.1.0, sc -d0 -t0 -\ -C+ -P+ -;+ -iinclude
 * The items of the HOSDMenu group of the power menu (top.xml): starts a program the way HOSDMenu does, but straight
 * from the navigator, through the OSDMenu MBR command "BootElf" (handleConfigPath: hdd0:<partition>:pfs:/<elf>,
 * hdd0:<partition>:PATINFO, mc?:/<elf>, cdrom, $HOSDSYS ...). Link arguments: elf=<path> and up to three
 * arg1=..arg3= for the program. Linux stops first as for any boot (bn -> /sbin/reboot -> rc.6).
 */

#include <core>
#include <bn>
#include <float>

#pragma dynamic 2048

#include "tag.inc"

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

#include "focus.inc"

#include "string.inc"

/* Opens the dialog with the text of the TEXT element msg_id and waits until it is ready. */
open_message_dialog(focus, msg_id[], pad_help)
{
    new args[128];
    {
        new msg[125];
        get_tag_attr("TEXT", msg_id, "value", msg, 125);
        sprintf(args, "msg=%s", msg);
    }
    new dialog = open_dialog(args);
    SetPubVar(dialog, "focus", focus);
    SetPubVar(dialog, "padhelp", pad_help);
    while (!GetPubVar(dialog, "ready"))
    {
        sleep;
    }
    return dialog;
}

#include "misc.inc"

#include "dom.inc"

#include "bootnative.inc"

const ARG_CELLS = BOOT_ARG_MAX / 4 + 1;

main()
{
    new args[5][ARG_CELLS];
    new count = 2;
    args[0] = "BootElf";
    GetArg("elf", args[1], ARG_CELLS);
    if (0 == args[1][0])
    {
        printf("boot_elf: no elf= argument\n");
        return;
    }
    new name[] = "arg?";
    for (new i = 1; i <= 3; i++)
    {
        name{3} = '0' + i;
        GetArg(name, args[count], ARG_CELLS);
        if (args[count][0])
        {
            count++;
        }
    }
    new focus = create_focus_plane2("focus");
    SetSystemParam(SYS_PADHELP, 0);
    open_message_dialog(focus, "msgsystem_bnexit_rebootwait", 0);
    boot_native(args, count);
    Destroy(Scene(0));
}
