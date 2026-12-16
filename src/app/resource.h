/*
 * The textures built into the program (resource.cpp), by index.
 */

#ifndef RESOURCE_H
#define RESOURCE_H

/* Loads the resource the first frame needs; the others follow with
   LoadResourceStep (one per call, 0 when none is left) or LoadResourceRest. */
void LoadResource();
int LoadResourceStep();
void LoadResourceRest();
void ReleaseResource();
int GetResource(int i);
void ReloadLogoResource(int classic);

/* Descriptor of the "cloud" pattern textures, filled by GetCloudInfo. */
struct CloudInfoS {
	/* 0x00 */ int count;  /* number of textures loaded */
	/* 0x04 */ int *ids;  /* points to g_cloudTex */
};
extern CloudInfoS CloudInfo;   /* the default cloud table */

/* The cloud table, with the patterns loaded on the first call (1 MB of
   files that only the Cloud objects use). */
CloudInfoS *GetCloudInfo();

#endif
