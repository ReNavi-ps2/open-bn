/*
 * The albums of the game page, the values and the columns of the game database (the sce_game table of game.db,
 * which bn fills with the games installed on the hard disk).
 */

/*
 * Albums (the album mode of the game page, kept in the aval GameAlbumMode), in the order of the radio buttons. Sony's
 * page has the hard disk and the disc; the tabs of ReNavi add the favorite and the recently started games and the
 * disc images that our daemons list in the database (USB storage, memory card emulators, PS1 images).
 */
const ALBUM_FAVORITE = 0; /* the games with an ATTR_FAVORITE row */
const ALBUM_RECENT = 1;   /* the games started last, from the ATTR_RECENT rows */
const ALBUM_HDD = 2;      /* the games installed on the hard disk, rows of the game database */
const ALBUM_USB = 3;      /* the disc images on USB storage (ATTR_USB) */
const ALBUM_MMCE = 4;     /* the disc images on a memory card emulator (ATTR_MMCE) */
const ALBUM_PS1 = 5;      /* the PS1 disc images (ATTR_PS1) */
const ALBUM_DISC = 6;     /* the disc in the drive */
const ALBUM_COUNT = 7;

/* Values of the content_subtype column. */
const SUBTYPE_PS2 = 0; /* a PlayStation 2 game */
const SUBTYPE_PS1 = 1; /* a PlayStation game */

/*
 * Values of the content_attr column. bn writes the games of the hard disk (0) and on a new scan deletes only those,
 * so the rows of ReNavi survive it: ATTR_FAVORITE and ATTR_RECENT hold only the uri of a game; the disc images are
 * written by our daemons (usbgames for USB and MMCE, the HD Loader and PS1 import).
 */
const ATTR_GAME = 0;
const ATTR_FAVORITE = 1;
const ATTR_USB = 2;
const ATTR_RECENT = 3; /* in the order of their rowid, the last started last */
const ATTR_MMCE = 4;
const ATTR_HDL = 5;    /* a game of an HD Loader partition, listed with the hard disk */
const ATTR_PS1 = 6;
const ATTR_ATA = 7;    /* a disc image on an internal HDD exFAT partition, listed with the hard disk */
const ATTR_SETTINGS = 256; /* the row that keeps the sort order, in content_type */
const ATTR_NEUTRINO_CFG = 257; /* per-game and global ("__default__") Neutrino settings in content_type */

/* The sort orders of the games, kept in the content_type of the ATTR_SETTINGS row. */
const SORT_NEWEST = 0; /* by install_date, newest first */
const SORT_OLDEST = 1;

/* The fields of datGetData for a row of sce_game (select *: the column number plus one). */
const COL_INST_SIZE = 3;         /* in megabytes */
const COL_TITLE = 4;
const COL_TITLE_ID = 5;
const COL_PUBLISHER_ID = 9;
const COL_INSTALL_DATE = 12;
const COL_URI = 15;              /* the partition of the game */
const COL_RESOURCE_PATH = 16;    /* the folder of the icon, the jackets and the manual */
const COL_IMAGE_COUNT = 19;      /* the number of jackets */
const COL_COPYRIGHT_IMGCOUNT = 22;
const COL_VIOLENCE_FLAG = 28;
const COL_CONTENT_TYPE = 29;
const COL_CONTENT_SUBTYPE = 30;  /* SUBTYPE_* */
const COL_ROWID = 32;            /* the rowid that the queries of the game page add (select *, rowid) */
