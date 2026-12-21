/*
 * sndextension.cpp: SndExtension, the sound natives.
 */

#ifndef SNDEXTENSION_H
#define SNDEXTENSION_H

void SndExtension_Init();
void SndExtension_Exit();
void bnDspInit(); /* sound driver setup and shutdown, also called by the movie module */
void bnDspExit();

/* SndExtension_Init in a thread of its own (the sound banks go to the SPU
   while the rest of the startup runs); SndExtension_WaitInit waits for it.
   Until then only SndExtension_SetSpdif may talk to the sound driver. */
void SndExtension_StartInit();
void SndExtension_WaitInit();

/* Tells the sound driver the SPDIF mode (sceSdRemote 5504: 2 = on, 0 = off),
   after SndExtension_Init if it is still running. */
void SndExtension_SetSpdif(int mode);

extern int g_dspFd;   /* file descriptor of /dev/dsp2, -1 while closed */

#endif
