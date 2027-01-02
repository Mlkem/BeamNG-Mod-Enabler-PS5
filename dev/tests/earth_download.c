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
static char response[4*1024*1024+1];
static void respond(int fd,int status,const char *type,const char *data,size_t n){
  assert(n<sizeof response);memcpy(response,data,n);response[n]=0;
}
#include "../../installer/earth.h"
int sceHttpsLoadCert(int ctx,int count,const EarthCert **list,const EarthCert *client,const EarthCert *key){
  assert(ctx==1 && (count==7 || count==1) && !client && !key);
  for(int i=0;i<count;i++){
    assert(list[i]->size==strlen(list[i]->ptr)+1);
    assert(strstr(list[i]->ptr,"-----BEGIN CERTIFICATE-----"));
  }
  return 0;
}
#ifdef LIVE_WINDOWS
#define WIN32_LEAN_AND_MEAN
#define BYTE WinByte
#define WORD WinWord
#include <windows.h>
#include <wininet.h>
#undef BYTE
#undef WORD
static HINTERNET session,request;
#else
static FILE *src;
static int attempt,failures;
#endif
int sceNetPoolCreate(const char*a,int b,int c){return 1;}
int sceSslInit(size_t n){return 1;}
int sceHttpInit(int a,int b,size_t n){return 1;}
int sceHttpCreateTemplate(int a,const char*b,int c,int d){return 1;}
int sceHttpCreateConnectionWithURL(int a,const char*b,int c){return 1;}
#ifdef LIVE_WINDOWS
int sceHttpCreateRequestWithURL(int a,int b,const char*c,uint64_t d){
  request=InternetOpenUrlA(session,c,NULL,0,INTERNET_FLAG_RELOAD|INTERNET_FLAG_NO_CACHE_WRITE|INTERNET_FLAG_NO_AUTO_REDIRECT,0);
  return request?1:-1;
}
#else
int sceHttpCreateRequestWithURL(int a,int b,const char*c,uint64_t d){rewind(src);return 1;}
#endif
int sceHttpSetAutoRedirect(int a,int b){return 0;}
int sceHttpSetResponseHeaderMaxSize(int a,size_t b){return 0;}
int sceHttpSetRecvTimeOut(int a,unsigned b){return 0;}
int sceHttpSendRequest(int a,const void*b,size_t n){
#ifndef LIVE_WINDOWS
  if(++attempt>1 && attempt<=failures+1)return (int)0x8095f00cu;
#endif
  return 0;
}
#ifdef LIVE_WINDOWS
int sceHttpGetStatusCode(int a,int*b){
  DWORD n=sizeof(*b);
  return HttpQueryInfoA(request,HTTP_QUERY_STATUS_CODE|HTTP_QUERY_FLAG_NUMBER,b,&n,NULL)?0:-1;
}
int sceHttpGetAllResponseHeaders(int a,char **p,size_t *len){
  static char data[65536];DWORD n=sizeof data;
  if(!HttpQueryInfoA(request,HTTP_QUERY_RAW_HEADERS_CRLF,data,&n,NULL))return -1;
  *p=data;*len=n;return 0;
}
int sceHttpReadData(int a,void*b,size_t n){
  DWORD got;
  return InternetReadFile(request,b,(DWORD)n,&got)?(int)got:-1;
}
int sceHttpDeleteRequest(int a){InternetCloseHandle(request);return 0;}
#else
int sceHttpGetStatusCode(int a,int*b){*b=attempt==1?302:200;return 0;}
int sceHttpGetAllResponseHeaders(int a,char **p,size_t *len){
  *p="Location: https://release-assets.githubusercontent.com/test\r\n";*len=strlen(*p);return 0;
}
int sceHttpReadData(int a,void*b,size_t n){return (int)fread(b,1,n,src);}
int sceHttpDeleteRequest(int a){return 0;}
#endif
#define END_FN(name) int name(int i){return 0;}
END_FN(sceHttpDeleteConnection)
END_FN(sceHttpDeleteTemplate)
END_FN(sceHttpTerm)
END_FN(sceSslTerm)
END_FN(sceNetPoolDestroy)
int main(int argc,char **argv){
  char target[128];
  const char good[]="HTTP/1.1 302 Found\r\nLocation: https://release-assets.githubusercontent.com/blob?a=b\r\n";
  const char bad[]="location: https://release-assets.githubusercontent.com.invalid/blob\r\n";
  assert(!earthRedirect(good,strlen(good),target,sizeof target));
  assert(!strcmp(target,"https://release-assets.githubusercontent.com/blob?a=b"));
  assert(earthRedirect(bad,strlen(bad),target,sizeof target)<0);
  assert(earthRedirect(good,strlen(good),target,10)<0);
#ifdef LIVE_WINDOWS
  assert(argc==2);
  session=InternetOpenA("BeamNG-Mod-Enabler-PS5/1.1",INTERNET_OPEN_TYPE_PRECONFIG,NULL,NULL,0);
  assert(session && mkdir_p(LOG_DIR)==0);
  assert(!strncmp(argv[1],"release/polygon/",16) || !strcmp(argv[1],"latest") || !strcmp(argv[1],"catalogue"));
  earthAPI(1,argv[1]);
  if(earth.file){
    while(earth.file)earthNext(-1);
    earthAPI(1,"next");
  }
  puts(response);
  InternetCloseHandle(session);
  return 0;
#else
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
  attempt=0;failures=3;
  earthAPI(1,path);
  assert(attempt==4 && !earth.file && strstr(response,"0x8095F00C") && !exists(earth.dest));
  attempt=0;failures=1;
  earthAPI(1,path);
  assert(attempt==3 && earth.file);
  while(earth.file)earthNext(-1);
  earthAPI(1,"next");
  assert(strstr(response,"\"ok\":true") && exists(earth.dest));
  int requests=attempt;
  earthAPI(1,path);assert(checking);
  earthAPI(1,"cancel");assert(exists(earth.dest));
  earthAPI(1,path);assert(checking);
  while(earth.file)earthNext(-1);
  earthAPI(1,"next");
  assert(attempt==requests && earth.done==earth.size && !transferError);
  path[strlen(path)-1]=path[strlen(path)-1]=='0'?'1':'0';
  earthAPI(1,path);assert(earth.file);
  while(earth.file)earthNext(-1);
  earthAPI(1,"next");
  assert(strstr(response,"verification failed") && exists(earth.dest) && !exists(EARTH_TMP));
  assert(earthSource("pack/../0/100/abc",url,sizeof url)<0);
  fclose(src);puts("Real ZIP verification, cancellation and bad digest handling passed");
#endif
}
