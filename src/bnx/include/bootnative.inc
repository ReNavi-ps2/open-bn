/*
 * The reboot into a program of the memory card or the hard disk through the MBR (BootNative of bn), with arguments
 * of our own. Needs encode_base64 and apply_rot13 of misc.inc and get_base64_char of dom.inc.
 */

/*
 * The longest argument: bn pads it with a NUL to a multiple of 8 bytes for the DES (err10021), and its Base64 must
 * fit the 256 bytes of a download slot (err10022) with the NUL.
 */
const BOOT_ARG_MAX = 183;

#if !defined encode_base64
forward encode_base64(data[], len, out[], out_max);
#endif
#if !defined apply_rot13
forward apply_rot13(text[]);
#endif

/*
 * Reboots with the count strings of args as the arguments of BootNative (the first one the command, such as
 * "BootHddApp" or "BootElf"), each passed through the boot DES under new keys, in Base64 and ROT13, after the keys
 * in Base64, as the scripts of Sony do. Ends the script; returns -1 without rebooting if an argument is too long.
 */
stock boot_native(args[][], count)
{
    for (new i = 0; i < count; i++)
    {
        if (strlen(args[i]) > BOOT_ARG_MAX)
        {
            printf("boot_native: argument %d too long\n", i);
            return -1;
        }
    }
    new keys[4];
    new encoded[65];
    new cipher[(BOOT_ARG_MAX + 8) / 4 + 1];
    err10019(keys);
    encoded{encode_base64(keys, 16, encoded, 64)} = 0;
    err10020();
    err10022(0, encoded);
    for (new i = 0; i < count; i++)
    {
        new len = err10021(args[i], cipher);
        encoded{encode_base64(cipher, len, encoded, 64)} = 0;
        apply_rot13(encoded);
        err10022(i + 1, encoded);
    }
    err10023(count + 1);
    return 0;
}
