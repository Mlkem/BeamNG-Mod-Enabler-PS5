// Optional downloads, driven one bounded chunk at a time by the local installer.
// No network client is initialized on the ordinary install path.
#include "vendor/sha256.c"
#include <stdint.h>
#include "earth_roots.h"
#include "earth_cdn.h"
typedef struct { const char *ptr; size_t size; } EarthCert;
int sceHttpsLoadCert(int,int,const EarthCert **,const EarthCert *,const EarthCert *);
static const EarthCert roots[]={
  {isrgX1,sizeof isrgX1},{isrgX2,sizeof isrgX2},
  {gtsR4,sizeof gtsR4},{globalSignECC4,sizeof globalSignECC4},
  {sectigoR46,sizeof sectigoR46},{userTrustRSA,sizeof userTrustRSA},{gtsR1,sizeof gtsR1}
};
static const char *earthNetworkError;
static int earthTrust(int ctx,int cdn) {
  static const EarthCert yr={isrgYR,sizeof isrgYR},yr2={leYR2,sizeof leYR2};
  static const EarthCert *direct[]={&yr,&yr2};
  static const EarthCert *list[sizeof roots/sizeof *roots];
  for(size_t i=0;i<sizeof list/sizeof *list;i++) list[i]=roots+i;
  int rc=(cdn==1 || cdn==2) ? sceHttpsLoadCert(ctx,1,&direct[cdn-1],NULL,NULL)
                           : sceHttpsLoadCert(ctx,sizeof list/sizeof *list,list,NULL,NULL);
  logmsg("EarthNG TLS registration (%s): 0x%08x",cdn==1?"Root YR":cdn==2?"YR2":"standard",(unsigned)rc);
  if(rc<0) earthNetworkError="Could not load HTTPS certificates. Check install.log.";
  return rc;
}
int sceNetPoolCreate(const char*,int,int);
int sceNetPoolDestroy(int);
int sceSslInit(size_t);
int sceSslTerm(int);
int sceHttpInit(int,int,size_t);
int sceHttpTerm(int);
int sceHttpCreateTemplate(int,const char*,int,int);
int sceHttpCreateConnectionWithURL(int,const char*,int);
int sceHttpCreateRequestWithURL(int,int,const char*,uint64_t);
int sceHttpDeleteRequest(int);
int sceHttpDeleteConnection(int);
int sceHttpDeleteTemplate(int);
int sceHttpSetAutoRedirect(int,int);
int sceHttpSetResponseHeaderMaxSize(int,size_t);
int sceHttpSetRecvTimeOut(int,unsigned);
int sceHttpSendRequest(int,const void*,size_t);
int sceHttpGetStatusCode(int,int*);
int sceHttpGetAllResponseHeaders(int,char**,size_t*);
int sceHttpReadData(int,void*,size_t);
#define RELEASE_INFO "https://api.github.com/repos/Alezx311/earthng/releases/latest"
#define PACK_INFO "https://dl.earthng.com/index.json"
#define EARTH_TMP LOG_DIR "/earth-download-v2.part"
static const char *transferError;
static int checking;
static char sourceURL[512];
static struct {
  int net,ssl,http,tpl,conn,req;
  FILE *file;
  char name[128],hash[65],dest[512];
  unsigned long long size,done;
  SHA256_CTX sha;
} earth={-1,-1,-1,-1,-1,-1};
static void earthEnd(void) {
  if(earth.file) { fclose(earth.file); earth.file=NULL; if(!checking) unlink(EARTH_TMP); }
  checking=0;
  if(earth.req>=0) sceHttpDeleteRequest(earth.req);
  if(earth.conn>=0) sceHttpDeleteConnection(earth.conn);
  if(earth.tpl>=0) sceHttpDeleteTemplate(earth.tpl);
  if(earth.http>=0) sceHttpTerm(earth.http);
  if(earth.ssl>=0) sceSslTerm(earth.ssl);
  if(earth.net>=0) sceNetPoolDestroy(earth.net);
  earth.net=earth.ssl=earth.http=earth.tpl=earth.conn=earth.req=-1;
}
// Use a fresh TLS connection for the GitHub CDN. Never log signed URLs.
static int earthRedirect(const char *headers,size_t len,char *out,size_t cap) {
  const char prefix[]="https://release-assets.githubusercontent.com/";
  const char key[]="location:";
  for(size_t i=0;i<len;) {
    size_t end=i;
    while(end<len && headers[end]!='\n' && headers[end]!='\0') end++;
    size_t j=0;
    while(j<sizeof key-1 && i+j<end) {
      char c=headers[i+j];
      if(c>='A' && c<='Z') c+='a'-'A';
      if(c!=key[j]) break;
      j++;
    }
    if(j==sizeof key-1) {
      i+=j;
      while(i<end && (headers[i]==' ' || headers[i]=='\t')) i++;
      if(end>i && headers[end-1]=='\r') end--;
      size_t n=end-i;
      if(n<=sizeof prefix-1 || n>=cap || memcmp(headers+i,prefix,sizeof prefix-1)) return -1;
      for(size_t k=i;k<end;k++) if((unsigned char)headers[k]<=32 || headers[k]=='\\') return -1;
      memcpy(out,headers+i,n);out[n]=0;return 0;
    }
    i=end+1;
  }
  return -1;
}
static int earthRequest(const char *url,int cdn) {
  int code=0;
  const char *host=cdn?"release-assets.githubusercontent.com":
      !strcmp(url,RELEASE_INFO)?"api.github.com":
      !strncmp(url,"https://github.com/",19)?"github.com":"dl.earthng.com";
  logmsg("EarthNG connecting to %s",host);
  earthNetworkError="Could not reach the official source. Check install.log.";
  // Preserve the system's TLS checks. Do not fall back to HTTP.
  if((earth.net=sceNetPoolCreate("EarthNG",1024*1024,0))<0 ||
     (earth.ssl=sceSslInit(2*1024*1024))<0 ||
     (earth.http=sceHttpInit(earth.net,earth.ssl,2*1024*1024))<0 ||
     earthTrust(earth.http,cdn)<0) {
    earthEnd();
    if(cdn==1 || cdn==2) return earthRequest(url,cdn+1);
    return -1;
  }
  if((earth.tpl=sceHttpCreateTemplate(earth.http,"BeamNG-Mod-Enabler-PS5/1.1",2,0))<0 ||
     (earth.conn=sceHttpCreateConnectionWithURL(earth.tpl,url,0))<0 ||
     (earth.req=sceHttpCreateRequestWithURL(earth.conn,0,url,0))<0) {
    logmsg("EarthNG network setup failed (%d %d %d %d %d %d)",earth.net,earth.ssl,earth.http,earth.tpl,earth.conn,earth.req);
    return -1;
  }
  sceHttpSetResponseHeaderMaxSize(earth.req,65536);
  sceHttpSetRecvTimeOut(earth.req,30000000);
  if(sceHttpSetAutoRedirect(earth.req,0)<0) return -1;
  int rc=sceHttpSendRequest(earth.req,NULL,0);
  if(rc>=0) rc=sceHttpGetStatusCode(earth.req,&code);
  if(rc>=0 && code>=300 && code<400 && !cdn && !strcmp(host,"github.com")) {
    static char target[8192];
    char *headers=NULL;size_t len=0;
    if(sceHttpGetAllResponseHeaders(earth.req,&headers,&len)<0 || !headers || len>65536 ||
       earthRedirect(headers,len,target,sizeof target)) {
      earthNetworkError="Unexpected GitHub download redirect.";return -1;
    }
    earthEnd();
    return earthRequest(target,1);
  }
  if(rc<0 || code!=200) {
    logmsg("EarthNG request failed for %s (network 0x%08x, HTTP %d)",host,(unsigned)rc,code);
    if((unsigned)rc==0x8095f00cu && (cdn==1 || cdn==2)) {
      earthEnd();
      return earthRequest(url,cdn+1);
    }
    if((unsigned)rc==0x8095f00cu) earthNetworkError=cdn?"GitHub file server certificate issuer not trusted (0x8095F00C).":"HTTPS certificate issuer not trusted (0x8095F00C).";
    else if(code==403 || code==429) earthNetworkError="Download service refused the request. Try again later.";
    return -1;
  }
  return 0;
}
static int earthOpen(const char *url) {return earthRequest(url,0);}
static void earthReply(int fd,const char *msg) {
  if(fd<0) {transferError=msg;return;}
  char body[384];
  snprintf(body,sizeof body,"{\"ok\":%s,\"message\":\"%s\",\"bytes\":%llu,\"total\":%llu,\"active\":%s,\"checking\":%s}",
      msg?"false":"true",msg?msg:"",earth.done,earth.size,earth.file?"true":"false",checking?"true":"false");
  respond(fd,200,"application/json",body,strlen(body));
}
static void earthFail(int fd,const char *reason) {
  logmsg("EarthNG: %s",reason);
  earthEnd();earthReply(fd,reason);
}
static void earthInfo(int fd,const char *url) {
  const int cap=4*1024*1024;
  char *buf=malloc(cap);
  if(!buf) { earthFail(fd,"Not enough memory for download metadata.");return; }
  if(earthOpen(url)) { free(buf);earthFail(fd,earthNetworkError);return; }
  int used=0,n=-1;
  while(used<cap && (n=sceHttpReadData(earth.req,buf+used,cap-used))>0) used+=n;
  if(n || !used || used==cap) earthFail(fd,"Incomplete catalogue.");
  else { earthEnd();respond(fd,200,"application/json",buf,used); }
  free(buf);
}
// Construct URLs locally. No endpoint accepts arbitrary paths, URLs or hostnames.
static int earthSource(const char *path,char *url,size_t cap) {
  char kind[8],id[81],tag[33],hash[65],extra;
  unsigned long long size=0;
  if(sscanf(path,"%7[a-z]/%80[a-z0-9-]/%32[0-9.v]/%llu/%64[0-9a-f]%c",
      kind,id,tag,&size,hash,&extra)!=5 || strlen(hash)!=64 || size<22 || size>8589934592ULL) return -1;
  if(!strcmp(kind,"release")) {
    unsigned a,b,c; char end;
    if(sscanf(tag,"v%u.%u.%u%c",&a,&b,&c,&end)!=3) return -1;
    if(strcmp(id,"planet") && strcmp(id,"polygon") && strcmp(id,"flora") && strcmp(id,"gallery")) return -1;
    snprintf(url,cap,"https://github.com/Alezx311/earthng/releases/download/%s/earthng_%s.zip",tag,id);
  } else if(!strcmp(kind,"pack") && !strcmp(tag,"0") &&
            strcmp(id,"planet") && strcmp(id,"polygon") && strcmp(id,"flora") && strcmp(id,"gallery")) {
    snprintf(url,cap,"https://dl.earthng.com/packs/%s/%.16s/earthng_%s.zip",id,hash,id);
  } else return -1;
  snprintf(earth.name,sizeof earth.name,"earthng_%s.zip",id);
  snprintf(earth.dest,sizeof earth.dest,MODS_DIR "/%s",earth.name);
  strcpy(earth.hash,hash);earth.size=size;earth.done=0;
  return 0;
}
static void earthStart(int fd) {
  earth.done=0;
  if(earthOpen(sourceURL)) { earthFail(fd,earthNetworkError);return; }
  earth.file=fopen(EARTH_TMP,"wb");
  if(!earth.file) { earthFail(fd,"Cannot create temporary ZIP.");return; }
  sha256_init(&earth.sha);
  earthReply(fd,NULL);
}
static void earthNext(int fd) {
  static unsigned char data[128*1024];
  if(!earth.file) { earthReply(fd,"No active download.");return; }
  unsigned long long until=earth.done+(checking?16:2)*1024*1024;
  while(earth.done<until) {
    int n=checking?(int)fread(data,1,sizeof data,earth.file):sceHttpReadData(earth.req,data,sizeof data);
    if(checking && ferror(earth.file)) {earthFail(fd,"Cannot read existing ZIP.");return;}
    if(n<0 || earth.done+(unsigned long long)n>earth.size) { earthFail(fd,"Download interrupted or wrong size.");return; }
    if(!n) {
      unsigned char digest[32];char hex[65];
      sha256_final(&earth.sha,digest);
      for(int i=0;i<32;i++) snprintf(hex+i*2,3,"%02x",digest[i]);
      if(checking) {
        earthEnd();
        if(earth.done!=earth.size || strcmp(hex,earth.hash)) {
          logmsg("EarthNG existing ZIP differs: %s",earth.name);
          earthStart(fd);return;
        }
        logmsg("EarthNG verified existing %s (%llu bytes)",earth.name,earth.done);
        earthReply(fd,NULL);return;
      }
      if(earth.done!=earth.size || strcmp(hex,earth.hash)) { earthFail(fd,"Download verification failed.");return; }
      int failed=fclose(earth.file);earth.file=NULL;
      if(failed) { unlink(EARTH_TMP);earthFail(fd,"Could not finish writing ZIP.");return; }
      char backup[512];
      snprintf(backup,sizeof backup,LOG_DIR "/%s.%ld.previous",earth.name,(long)time(NULL));
      int old=exists(earth.dest);
      if(old && (exists(backup) || is_dir(earth.dest) || rename(earth.dest,backup))) {
        unlink(EARTH_TMP);earthFail(fd,"Could not back up existing pack.");return;
      }
      if(rename(EARTH_TMP,earth.dest)) {
        if(old && rename(backup,earth.dest)) logmsg("Restore manually from %s",backup);
        unlink(EARTH_TMP);earthFail(fd,"Could not install verified pack.");return;
      }
      logmsg("EarthNG verified %s (%llu bytes)",earth.name,earth.done);
      if(old) logmsg("Prior version kept in %s",backup);
      earthEnd();earthReply(fd,NULL);return;
    }
    if(!checking && fwrite(data,1,n,earth.file)!=(size_t)n) { earthFail(fd,"Write failed. Check free space.");return; }
    sha256_update(&earth.sha,data,n);earth.done+=n;
    // Always read EOF before reporting 100 percent.
    if(earth.done==earth.size) until=earth.done+1;
  }
  earthReply(fd,NULL);
}
static void earthAPI(int fd,const char *path) {
  if(!strcmp(path,"cancel")) { earthEnd();earthReply(fd,NULL);return; }
  if(!strcmp(path,"next")) { earthReply(fd,transferError);return; }
  if(earth.file) { earthReply(fd,"Finish or cancel the current transfer first.");return; }
  if(!strcmp(path,"latest")) { earthInfo(fd,RELEASE_INFO);return; }
  if(!strcmp(path,"catalogue")) { earthInfo(fd,PACK_INFO);return; }
  transferError=NULL;
  if(earthSource(path,sourceURL,sizeof sourceURL)) { earthReply(fd,"Invalid EarthNG selection.");return; }
  if(mkdir_p(MODS_DIR)) { earthFail(fd,"Cannot create the mods folder.");return; }
  struct stat st;
  if(!stat(earth.dest,&st) && !is_dir(earth.dest) && (unsigned long long)st.st_size==earth.size &&
     (earth.file=fopen(earth.dest,"rb"))!=NULL) {
    checking=1;sha256_init(&earth.sha);
    logmsg("EarthNG checking installed %s",earth.name);
    earthReply(fd,NULL);return;
  }
  earthStart(fd);
}
