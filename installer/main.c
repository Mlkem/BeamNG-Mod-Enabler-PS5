// BeamNG Mod Enabler for PS5: installer with a web interface.
//
// The ELF starts a small web server on the console and opens it in the PS5
// browser. The page shows what is installed and has Install / Uninstall
// buttons. The game files themselves are never touched; everything goes to
//
//   /data/homebrew/backports/PPSA30451/game/**   (overlay, mounted by ShadowMount+)
//   /data/beamng/user/current/mods/ps5repo.zip   (repository mod)
//   /data/beamng-mod-enabler/install.log          (what the installer did)
//
// The installer files are embedded in the ELF (files.s, made by build-installer.ps1).

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

#define APP_NAME "BeamNG Mod Enabler for PS5"
#define APP_VERSION "1.1.0-rc7"
#define PORT 8095
#define IDLE_EXIT_SECONDS 120
#define MAX_RUNTIME_SECONDS (60 * 60)

#define TITLE_ID "PPSA30451"
#define OVERLAY_ROOT "/data/homebrew/backports/" TITLE_ID "/game"
#define MODS_DIR "/data/beamng/user/current/mods"
#define LOG_DIR "/data/beamng-mod-enabler"
#define LOG_FILE LOG_DIR "/install.log"

#define FILE(name) \
  extern const unsigned char name[]; \
  extern const unsigned char name##_end[]

FILE(f_startup_ini);
FILE(f_main_css);
FILE(f_modmanager);
FILE(f_rt_modules);
FILE(f_ps5repo_zip);
FILE(f_index_html);

static const struct {
  const char* path;
  const unsigned char* data;
  const unsigned char* end;
  const char* what;
} files[] = {
  { OVERLAY_ROOT "/startup.ini", f_startup_ini, f_startup_ini_end, "Points the game at a writable user folder" },
  { OVERLAY_ROOT "/ui/entrypoints/main/main.css", f_main_css, f_main_css_end, "Visible controller focus in Mods" },
  { OVERLAY_ROOT "/ui/modules/modmanager/modmanager.js", f_modmanager, f_modmanager_end, "Search keyboard, controller navigation and mod list refresh" },
  { OVERLAY_ROOT "/ui/ui-vue/dist/rt-modules.js", f_rt_modules, f_rt_modules_end, "Mods button in the main menu" },
  { MODS_DIR "/ps5repo.zip", f_ps5repo_zip, f_ps5repo_zip_end, "Repository catalog, sorting and category filters" },
};
#define FILE_COUNT (sizeof files / sizeof files[0])

int sceKernelSendNotificationRequest(int, void*, size_t, int);
int sceUserServiceInitialize(void*);
int sceSystemServiceLaunchWebBrowser(const char*, void*);

// ---------- log ----------

#define LOG_LINES 60
#define LOG_LINE 240
static char logbuf[LOG_LINES][LOG_LINE];
static int logpos = 0, logcount = 0;
static FILE* logfile = NULL;

static void logmsg(const char* fmt, ...) {
  char line[LOG_LINE];
  va_list ap;
  va_start(ap, fmt);
  vsnprintf(line, sizeof line, fmt, ap);
  va_end(ap);

  time_t now = time(NULL);
  struct tm tm;
  localtime_r(&now, &tm);
  char stamp[32];
  strftime(stamp, sizeof stamp, "%H:%M:%S", &tm);

  snprintf(logbuf[logpos], LOG_LINE, "%s %s", stamp, line);
  logpos = (logpos + 1) % LOG_LINES;
  if (logcount < LOG_LINES) logcount++;
  if (logfile) {
    fprintf(logfile, "%s %s\n", stamp, line);
    fflush(logfile);
  }
}

static void notify(const char* msg) {
  struct { char pad[45]; char message[3075]; } req;
  memset(&req, 0, sizeof req);
  strncpy(req.message, msg, sizeof req.message - 1);
  sceKernelSendNotificationRequest(0, &req, sizeof req, 0);
}

// ---------- file helpers ----------

static int exists(const char* path) { return access(path, F_OK) == 0; }

static int mkdir_p(const char* path) {
  char buf[1024];
  size_t len = strlen(path);
  if (len >= sizeof buf) return -1;
  memcpy(buf, path, len + 1);
  for (char* p = buf + 1; *p; p++) {
    if (*p == '/') {
      *p = '\0';
      if (mkdir(buf, 0777) != 0 && errno != EEXIST) { *p = '/'; return -1; }
      *p = '/';
    }
  }
  return (mkdir(buf, 0777) == 0 || errno == EEXIST) ? 0 : -1;
}

static int write_file(const char* path, const unsigned char* data, const unsigned char* end) {
  char dir[1024];
  const char* slash = strrchr(path, '/');
  size_t n = slash ? (size_t)(slash - path) : 0;
  if (n >= sizeof dir) return -1;
  memcpy(dir, path, n);
  dir[n] = '\0';
  if (mkdir_p(dir) != 0) { logmsg("Could not create folder %s (errno %d)", dir, errno); return -1; }

  int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  if (fd < 0) { logmsg("Could not open %s (errno %d)", path, errno); return -1; }
  size_t size = end - data, off = 0;
  while (off < size) {
    ssize_t w = write(fd, data + off, size - off);
    if (w <= 0) { logmsg("Could not write %s (errno %d)", path, errno); close(fd); return -1; }
    off += w;
  }
  if (close(fd)) return -1;
  logmsg("Wrote %s (%lu bytes)", path, (unsigned long)size);
  return 0;
}

// "same" (identical to this installer), "differs", "missing"
static const char* file_state(const unsigned char* data, const unsigned char* end, const char* path) {
  int fd = open(path, O_RDONLY);
  if (fd < 0) return "missing";
  size_t size = end - data, off = 0;
  int same = 1;
  static char buf[65536];
  while (off < size) {
    size_t remaining=size-off;
    ssize_t r = read(fd, buf, remaining<sizeof buf ? remaining : sizeof buf);
    if (r <= 0) { same = 0; break; }
    if (memcmp(buf, data + off, r) != 0) { same = 0; break; }
    off += r;
  }
  same = same && off == size && read(fd, buf, 1) == 0;
  close(fd);
  return same ? "same" : "differs";
}

static int is_dir(const char* path) { struct stat st; return stat(path, &st) == 0 && S_ISDIR(st.st_mode); }

// ---------- install / uninstall ----------

static int do_install(void) {
  logmsg("Installing " APP_NAME " " APP_VERSION);
  char dir[128], temp[FILE_COUNT][192], old[FILE_COUNT][192];
  int changed[FILE_COUNT]={0}, moved[FILE_COUNT]={0}, installed[FILE_COUNT]={0};
  int count=0;
  for (size_t i = 0; i < FILE_COUNT; i++) {
    if (!strcmp(file_state(files[i].data,files[i].end,files[i].path),"same")) continue;
    changed[i]=1;
    count++;
  }
  if (!count) { logmsg("All files already match."); return 0; }
  snprintf(dir,sizeof dir,LOG_DIR "/upgrade-%ld",(long)time(NULL));
  if (mkdir(dir,0755)) { logmsg("Cannot create backup folder %s",dir); return 1; }
  logmsg("Backup folder %s",dir);
  for (size_t i=0;i<FILE_COUNT;i++) {
    snprintf(temp[i],sizeof temp[i],"%s/%lu.new",dir,(unsigned long)i);
    snprintf(old[i],sizeof old[i],"%s/%lu.old",dir,(unsigned long)i);
  }
  for (size_t i=0;i<FILE_COUNT;i++) if (changed[i]) {
    char parent[1024];
    snprintf(parent,sizeof parent,"%s",files[i].path);
    *strrchr(parent,'/')=0;
    if (mkdir_p(parent) || write_file(temp[i],files[i].data,files[i].end) ||
        strcmp(file_state(files[i].data,files[i].end,temp[i]),"same")) goto rollback;
  }
  for (size_t i=0;i<FILE_COUNT;i++) if (changed[i]) {
    struct stat st;
    if (!lstat(files[i].path,&st)) {
      if (!S_ISREG(st.st_mode)) goto rollback;
      logmsg("Saving %s as %s",files[i].path,old[i]);
      if (rename(files[i].path,old[i])) goto rollback;
      moved[i]=1;
    } else if (errno!=ENOENT) goto rollback;
    if (rename(temp[i],files[i].path)) goto rollback;
    installed[i]=1;
  }
  logmsg("Installed. Wait for any mount cache rebuild before starting BeamNG.");
  return 0;
rollback:
  logmsg("Install failed. Rolling back from %s",dir);
  for (size_t i=0;i<FILE_COUNT;i++) {
    if (moved[i]) {
      if (rename(old[i],files[i].path)) logmsg("Restore manually: %s to %s",old[i],files[i].path);
    } else if (installed[i] && unlink(files[i].path)) logmsg("Check %s",files[i].path);
    unlink(temp[i]);
  }
  return 1;
}

// Removes only the files this installer wrote and only folders that are empty
// afterwards. The game's user folder (settings, saves, mods) stays.
static int do_uninstall(void) {
  int failed = 0;
  logmsg("Uninstalling " APP_NAME);
  if (exists("/data/beamng/user/current/ps5-original.json") ||
      exists("/data/beamng/user/current/ps5-paused.json")) {
    logmsg("Restore defaults in Options and start BeamNG once before uninstalling.");
    return 1;
  }
  for (size_t i = 0; i < FILE_COUNT; i++) {
    if (!exists(files[i].path)) { logmsg("Not present: %s", files[i].path); continue; }
      if (strcmp(file_state(files[i].data,files[i].end,files[i].path),"same")) {
        logmsg("Keeping changed file %s",files[i].path); failed++; continue;
      }
    if (unlink(files[i].path) != 0) { logmsg("Could not delete %s (errno %d)", files[i].path, errno); failed++; }
    else logmsg("Deleted %s", files[i].path);
  }
  const char* dirs[] = {
    OVERLAY_ROOT "/ui/modules/modmanager", OVERLAY_ROOT "/ui/modules", OVERLAY_ROOT "/ui/entrypoints/main",
    OVERLAY_ROOT "/ui/entrypoints", OVERLAY_ROOT "/ui/ui-vue/dist", OVERLAY_ROOT "/ui/ui-vue",
    OVERLAY_ROOT "/ui", OVERLAY_ROOT, "/data/homebrew/backports/" TITLE_ID,
  };
  for (size_t i = 0; i < sizeof dirs / sizeof dirs[0]; i++) {
    if (is_dir(dirs[i])) rmdir(dirs[i]);  // fails quietly when other files are in it
  }
  logmsg(failed ? "Some files could not be deleted. See " LOG_FILE "."
                : "Removed. Your settings, saves and mods in /data/beamng/user were kept.");
  return failed;
}

// ---------- http ----------

static int send_all(int fd, const char* data, size_t len) {
  while (len > 0) {
#ifdef MSG_NOSIGNAL
    ssize_t w = send(fd, data, len, MSG_NOSIGNAL);
#else
    ssize_t w = send(fd, data, len, 0);
#endif
    if (w <= 0) return -1;
    data += w;
    len -= w;
  }
  return 0;
}

static int respond(int fd, int code, const char* type, const char* body, size_t len) {
  char head[256];
  int n = snprintf(head, sizeof head,
      "HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %lu\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
      code, code == 200 ? "OK" : code == 204 ? "No Content" : "Not Found", type, (unsigned long)len);
  if (send_all(fd, head, n) != 0) return -1;
  return len ? send_all(fd, body, len) : 0;
}

static void json_str(char* out, size_t cap, const char* s) {
  size_t o = 0;
  for (; *s && o + 2 < cap; s++) {
    if (*s == '"' || *s == '\\') out[o++] = '\\';
    if (*s == '\n') { out[o++] = '\\'; out[o++] = 'n'; continue; }
    out[o++] = *s;
  }
  out[o] = '\0';
}

static void status_json(char* out, size_t cap) {
  size_t o = 0;
  int same = 0, differs = 0, missing = 0;
  o += snprintf(out + o, cap - o, "{\"app\":\"%s\",\"version\":\"%s\",\"built\":\"%s\",\"files\":[", APP_NAME, APP_VERSION, __DATE__);
  for (size_t i = 0; i < FILE_COUNT; i++) {
    const char* st = file_state(files[i].data, files[i].end, files[i].path);
    if (!strcmp(st, "same")) same++;
    else if (!strcmp(st, "differs")) differs++;
    else missing++;
    o += snprintf(out + o, cap - o, "%s{\"path\":\"%s\",\"what\":\"%s\",\"state\":\"%s\"}", i ? "," : "", files[i].path, files[i].what, st);
  }
  const char* state = missing == FILE_COUNT ? "missing" : differs ? "update" : same == FILE_COUNT ? "installed" : "partial";
  o += snprintf(out + o, cap - o, "],\"state\":\"%s\",\"userFolder\":%s,\"overlayFolder\":%s,\"busy\":%s,\"log\":[",
      state, exists("/data/beamng/user/current") ? "true" : "false",
      is_dir("/data/homebrew/backports") ? "true" : "false", "false");
  int first = 1;
  for (int i = 0; i < logcount; i++) {
    char line[LOG_LINE * 2];
    int idx = (logpos - logcount + i + LOG_LINES) % LOG_LINES;
    json_str(line, sizeof line, logbuf[idx]);
    o += snprintf(out + o, cap - o, "%s\"%s\"", first ? "" : ",", line);
    first = 0;
  }
  snprintf(out + o, cap - o, "]}");
}

// Controller choices use a compact, bounded format shared with ps5profiles.lua.
#define USER_DIR "/data/beamng/user/current"
#define OPTIONS USER_DIR "/ps5-options.txt"
#define REPORT USER_DIR "/ps5-report.txt"
#define BACKUP USER_DIR "/ps5-original.json"
#define SAFE USER_DIR "/ps5-paused.json"
#define LIMITS "6523333344222111"
#define DEFAULTS "0000000000000000"
static int valid_options(const char *s) {
  if (strlen(s) != sizeof LIMITS - 1) return 0;
  for (size_t i = 0; i < sizeof LIMITS - 1; ++i)
    if (s[i] < '0' || s[i] > LIMITS[i]) return 0;
  return 1;
}
static int save_options(const char *value) {
  if (!valid_options(value)) return -1;
  const unsigned char *data = (const unsigned char *)value;
  if (write_file(OPTIONS ".new", data, data + strlen(value))) return -1;
  if (rename(OPTIONS ".new", OPTIONS)) { unlink(OPTIONS ".new"); return -1; }
  return 0;
}
static void read_small(const char *path, char *out, size_t cap) {
  int fd = open(path, O_RDONLY);
  ssize_t n = fd < 0 ? -1 : read(fd, out, cap - 1);
  if (fd >= 0) close(fd);
  out[n > 0 ? n : 0] = 0;
}
// Keep log text, paths and console identifiers off the report. Count only
// known messages in the tail, which can include unrelated warnings.
static void append_counts(char *text, size_t size) {
  if (!text[0]) return;
  FILE *fp = fopen(USER_DIR "/beamng.log", "rb");
  if (!fp) return;
  if (fseek(fp, -262144L, SEEK_END) != 0) rewind(fp);
  char line[1024];
  int textures = 0, shaders = 0, lua = 0, deps = 0;
  while (fgets(line, sizeof line, fp)) {
    if (strstr(line, "Missing source texture") || strstr(line, "Missing Terrain texture")) textures++;
    if (strstr(line, "Failed to find shader")) shaders++;
    if (strstr(line, "GameEngineLua:Exception")) lua++;
    if (strstr(line, "missing dependency") || strstr(line, "Missing dependency")) deps++;
  }
  fclose(fp);
  size_t n = strlen(text);
  snprintf(text+n, size-n, "\nCurrent log tail (not a crash diagnosis)\nTexture warnings %d / shader warnings %d / Lua exceptions %d / missing dependencies %d",
           textures, shaders, lua, deps);
}
static void options_api(int fd, const char *method, const char *path) {
  char value[24], body[200];
  int ok = 1;
  if (!strcmp(method, "POST") && !strncmp(path, "/api/options/", 13)) {
    ok = !save_options(path+13);
  } else if (!strcmp(method, "POST") && !strcmp(path, "/api/clear-report")) {
    ok = !exists(REPORT) || !unlink(REPORT);
  } else if (!strcmp(method, "GET") && !strcmp(path, "/api/report")) {
    char text[2048];
    read_small(REPORT, text, sizeof text);
    append_counts(text, sizeof text);
    respond(fd, 200, "text/plain; charset=utf-8", text, strlen(text));
    return;
  } else if (strcmp(method, "GET") || strcmp(path, "/api/options")) {
    ok = 0;
  }
  read_small(OPTIONS, value, sizeof value);
  snprintf(body, sizeof body, "{\"ok\":%s,\"value\":\"%s\",\"backup\":%d,\"paused\":%d}",
           ok ? "true" : "false", valid_options(value) ? value : DEFAULTS, exists(BACKUP), exists(SAFE));
  respond(fd, 200, "application/json", body, strlen(body));
}

#include "earth.h"
static int earthHeader(const char *request) {
  const char *key="x-earthng: 1\r\n";
  while ((request=strstr(request,"\r\n"))) {
    request+=2;
    if (!strncmp(request,"\r\n",2)) break;
    size_t i=0;
    while (key[i] && (request[i]==key[i] ||
           (request[i]>='A' && request[i]<='Z' && request[i]+32==key[i]))) i++;
    if (!key[i]) return 1;
  }
  return 0;
}
static void handle(int fd, int* quit) {
  // This server handles one request at a time. Keep the large buffers
  // off the caller's stack, including during browser startup.
  static char req[8192];
  size_t len = 0;
  while (len < sizeof req - 1) {
    ssize_t r = recv(fd, req + len, sizeof req - 1 - len, 0);
    if (r <= 0) break;
    len += r;
    req[len] = '\0';
    if (strstr(req, "\r\n\r\n")) break;
  }
  req[len] = '\0';
  char method[8] = "", path[512] = "";
  sscanf(req, "%7s %511s", method, path);
  logmsg("%s %s", method, path);

  static char body[16384];
  if (!strcmp(method, "GET") && (!strcmp(path, "/") || !strcmp(path, "/index.html"))) {
    respond(fd, 200, "text/html; charset=utf-8", (const char*)f_index_html, f_index_html_end - f_index_html);
  } else if (!strcmp(method,"POST") && !strncmp(path,"/api/earth/",11) &&
             earthHeader(req)) {
    earthAPI(fd,path+11);
  } else if (!strncmp(path, "/api/options", 12) || !strcmp(path, "/api/report") || !strcmp(path, "/api/clear-report")) {
    options_api(fd, method, path);
  } else if (!strcmp(method, "GET") && !strcmp(path, "/api/status")) {
    status_json(body, sizeof body);
    respond(fd, 200, "application/json", body, strlen(body));
  } else if (!strcmp(method, "POST") && !strcmp(path, "/api/install")) {
    int failed = do_install();
    notify(failed ? APP_NAME ": install finished with errors, see the page or " LOG_FILE
                  : APP_NAME " installed. Start the game: Main menu > Mods > Repository.");
    status_json(body, sizeof body);
    respond(fd, 200, "application/json", body, strlen(body));
  } else if (!strcmp(method, "POST") && !strcmp(path, "/api/uninstall")) {
    if (exists(BACKUP) || exists(SAFE)) {
      logmsg("Restore defaults and launch BeamNG once before removing the mod.");
      status_json(body, sizeof body);
      respond(fd, 200, "application/json", body, strlen(body));
      return;
    }
    if (exists(OPTIONS)) unlink(OPTIONS);
    int failed = do_uninstall();
    notify(failed ? APP_NAME ": uninstall finished with errors" : APP_NAME " removed. Settings and saves were kept.");
    status_json(body, sizeof body);
    respond(fd, 200, "application/json", body, strlen(body));
  } else if (!strcmp(method, "POST") && !strcmp(path, "/api/quit")) {
    if(earth.file) {
      respond(fd,200,"application/json","{\"ok\":false}",12);
      return;
    }
    *quit = 1;
    logmsg("Close requested. Waiting for browser to leave.");
    respond(fd, 200, "application/json", "{\"ok\":true}", 11);
  } else if (!strcmp(method, "GET") && !strcmp(path, "/favicon.ico")) {
    respond(fd, 204, "image/x-icon", "", 0);
  } else {
    respond(fd, 404, "text/plain", "not found", 9);
  }
}

static int serve(void) {
  int s = socket(AF_INET, SOCK_STREAM, 0);
  if (s < 0) { logmsg("socket failed (errno %d)", errno); return -1; }
  int on = 1;
  setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
  struct sockaddr_in addr;
  memset(&addr, 0, sizeof addr);
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  int port=PORT;
  for (;port<=PORT+9;port++) {
    addr.sin_port = htons(port);
    if (!bind(s,(struct sockaddr*)&addr,sizeof addr)) break;
    logmsg("Port %d unavailable (errno %d)",port,errno);
  }
  if (port>PORT+9 || listen(s,4)) {
    notify(APP_NAME ": local page unavailable. Check install.log.");
    close(s);
    return -1;
  }
  char url[64];
  snprintf(url,sizeof url,"http://127.0.0.1:%d/",port);
  int user_rc=sceUserServiceInitialize(0);
  logmsg("Browser launch requested (%s), user service 0x%08x",url,(unsigned)user_rc);
  int browser_rc=user_rc ? user_rc : sceSystemServiceLaunchWebBrowser(url,0);
  logmsg("Browser launch returned 0x%08x, waiting for first request",(unsigned)browser_rc);
  if(browser_rc) {notify(APP_NAME ": browser unavailable.");close(s);return -1;}
  time_t start = time(NULL), last = start;
  int quit = 0, connected = 0;
  while (!quit) {
    time_t now = time(NULL);
    if(!connected && now-start>=25) {logmsg("No browser connection after 25s. Closing.");break;}
    if (!earth.file && (now-start>MAX_RUNTIME_SECONDS || now-last>IDLE_EXIT_SECONDS)) { logmsg("Closing (no page open)"); break; }
    // The browser only observes progress. Keep processing if WebKit goes idle.
    if (earth.file) {
      earthNext(-1);
      last=time(NULL);
      if(!earth.file) start=last;
    }
    struct pollfd pfd = { s, POLLIN, 0 };
    if (poll(&pfd, 1, earth.file ? 0 : 1000) <= 0) continue;
    int fd = accept(s, NULL, NULL);
    if (fd < 0) continue;
    if(!connected) {logmsg("Browser connected");connected=1;}
#ifdef SO_NOSIGPIPE
    int noPipe=1;
    setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&noPipe,sizeof noPipe);
#endif
    last = time(NULL);
    struct timeval tv = { 10, 0 };
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    int downloading = earth.file != NULL;
    handle(fd, &quit);
    last = time(NULL);
    if (downloading && !earth.file) start = last;
    close(fd);
  }
  if(quit) {
    // Leave the browser's origin available while Circle dismisses the page.
    // Only handle the closing heartbeat here. No further install actions.
    time_t closing=time(NULL), seen=closing;
    while(time(NULL)-seen<12 && time(NULL)-closing<120) {
      struct pollfd pfd={s,POLLIN,0};
      if(poll(&pfd,1,500)<=0) continue;
      int client=accept(s,NULL,NULL);
      if(client<0) continue;
      struct timeval tv={2,0};
      setsockopt(client,SOL_SOCKET,SO_RCVTIMEO,&tv,sizeof tv);
      setsockopt(client,SOL_SOCKET,SO_SNDTIMEO,&tv,sizeof tv);
#ifdef SO_NOSIGPIPE
      int noPipe=1;
      setsockopt(client,SOL_SOCKET,SO_NOSIGPIPE,&noPipe,sizeof noPipe);
#endif
      static char line[8192];
      size_t used=0;
      line[0]=0;
      while(used<sizeof line-1 && !strstr(line,"\r\n\r\n")) {
        ssize_t n=recv(client,line+used,sizeof line-1-used,0);
        if(n<=0) break;
        used+=n;line[used]=0;
      }
      if(!strncmp(line,"GET /api/closing ",17)) {
        seen=time(NULL);
        respond(client,204,"text/plain","",0);
      } else respond(client,200,"application/json","{\"ok\":false}",12);
      close(client);
    }
    logmsg("Close grace ended, last heartbeat %ld seconds ago",(long)(time(NULL)-seen));
  }
  close(s);
  return 0;
}

int main(void) {
  notify(APP_NAME " " APP_VERSION " is starting.");
  mkdir_p(LOG_DIR);
  logfile = fopen(LOG_FILE, "a");
  logmsg("---- " APP_NAME " " APP_VERSION " installer started");

  int r = serve();
  logmsg("Listener stopped (result %d)",r);
  earthEnd();
  logmsg("Installer cleanup complete");

  if (logfile) fclose(logfile);
  (void)r;
  return 0;
}
