// Compile on a host with a C11 compiler. Run in a fresh temporary directory.
// Arguments: official polygon ZIP, release tag, expected SHA256.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <assert.h>
#include <sys/stat.h>
#ifdef _WIN32
#include <io.h>
#include <direct.h>
#define unlink _unlink
#define make_dir(p) _mkdir(p)
#else
#include <unistd.h>
#define make_dir(p) mkdir(p,0700)
#endif
#define MODS_DIR "mods"
#define LOG_DIR "log"
#define logmsg(...) ((void)0)
static int exists(const char *p){struct stat st;return stat(p,&st)==0;}
static int is_dir(const char *p){(void)p;return 0;}
static int mkdir_p(const char *p){return exists(p)?0:make_dir(p);}
static char response[256];
static void respond(int fd,int status,const char *type,const char *data,size_t n){
  assert(n<sizeof response);memcpy(response,data,n);response[n]=0;
}
#include "../../installer/earth.h"
static FILE *src;
int sceNetPoolCreate(const char*a,int b,int c){return 1;}
int sceSslInit(size_t n){return 1;}
int sceHttpInit(int a,int b,size_t n){return 1;}
int sceHttpCreateTemplate(int a,const char*b,int c,int d){return 1;}
int sceHttpCreateConnectionWithURL(int a,const char*b,int c){return 1;}
int sceHttpCreateRequestWithURL(int a,int b,const char*c,uint64_t d){rewind(src);return 1;}
int sceHttpSetAutoRedirect(int a,int b){return 0;}
int sceHttpSetResponseHeaderMaxSize(int a,size_t b){return 0;}
int sceHttpSetRecvTimeOut(int a,unsigned b){return 0;}
int sceHttpSendRequest(int a,const void*b,size_t n){return 0;}
int sceHttpGetStatusCode(int a,int*b){*b=200;return 0;}
int sceHttpReadData(int a,void*b,size_t n){return (int)fread(b,1,n,src);}
#define END_FN(name) int name(int i){return 0;}
END_FN(sceHttpDeleteRequest)
END_FN(sceHttpDeleteConnection)
END_FN(sceHttpDeleteTemplate)
END_FN(sceHttpTerm)
END_FN(sceSslTerm)
END_FN(sceNetPoolDestroy)
int main(int argc,char **argv){
  assert(argc==4 && !exists(LOG_DIR) && !exists(MODS_DIR));
  assert(make_dir(LOG_DIR)==0);
  src=fopen(argv[1],"rb");assert(src);
  fseek(src,0,SEEK_END);long size=ftell(src);
  char path[256],url[512];
  snprintf(path,sizeof path,"release/polygon/%s/%ld/%s",argv[2],size,argv[3]);
  assert(!earthSource(path,url,sizeof url));
  assert(strstr(url,"/earthng_polygon.zip"));
  earthAPI(1,path);assert(earth.file);
  earthAPI(1,"cancel");assert(!exists(EARTH_TMP) && !exists(earth.dest));
  earthAPI(1,path);
  while(earth.file)earthAPI(1,"next");
  assert(strstr(response,"\"ok\":true") && exists(earth.dest));
  path[strlen(path)-1]=path[strlen(path)-1]=='0'?'1':'0';
  earthAPI(1,path);assert(earth.file);
  while(earth.file)earthAPI(1,"next");
  assert(strstr(response,"verification failed") && exists(earth.dest) && !exists(EARTH_TMP));
  assert(earthSource("pack/../0/100/abc",url,sizeof url)<0);
  fclose(src);puts("Real ZIP verification, cancellation and bad digest handling passed");
}
