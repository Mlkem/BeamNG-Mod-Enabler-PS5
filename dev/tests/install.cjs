// Exercise the install transaction against an isolated in-memory filesystem.
// Run from project root with LLVM (clang and wasm-ld) on PATH.
const fs=require('fs'), os=require('os'), path=require('path'),assert=require('assert')
const src=fs.readFileSync('installer/main.c','utf8')
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'beam-test-'))
const harness=`
typedef unsigned size_t;
#define FILE_COUNT 3
#define LOG_DIR "log"
#define APP_NAME "test"
#define APP_VERSION "test"
#define ENOENT 2
#define S_ISREG(m) ((m)==1)
#define logmsg(...) ((void)0)
#define time(x) 1
struct stat { int st_mode; };
int errno;
struct item {char *path,*data,*end;} files[]={{"a/0","n",0},{"a/1","n",0},{"a/2","n",0}};
int disk[9],fail;
int id(const char *p){return p[2]-48;}
int mkdir(const char *p,int mode){return 0;}
int mkdir_p(const char *p){return 0;}
char *strrchr(char *p,int c){return p+1;}
int strcmp(const char*a,const char*b){return *a-*b;}
#define snprintf(buf,size,fmt,arg,...) format(buf,fmt,(unsigned long)(arg), ##__VA_ARGS__)
int format(char *p,const char *fmt,unsigned long arg,...){
 p[0]='a'; p[1]='/'; p[3]=0;
 if(fmt[1]=='s' && !fmt[2]) p[2]=((char*)arg)[2];
 else if(fmt[0]=='%' && fmt[2]){
   __builtin_va_list ap;
   __builtin_va_start(ap,arg);
   p[2]=48+__builtin_va_arg(ap,unsigned long)+(fmt[7]=='n'?3:6);
   __builtin_va_end(ap);
 }
 return 0;
}
int lstat(const char*p,struct stat*s){s->st_mode=1;errno=2;return disk[id(p)]?0:-1;}
int write_file(char*p,char*d,char*e){disk[id(p)]=fail==10+id(p)?5:9;return 0;}
char* file_state(char*d,char*e,const char*p){return disk[id(p)]==9?"same":"differs";}
int rename(const char*a,const char*b){int i=id(a),j=id(b);if(fail==i)return -1;disk[j]=disk[i];disk[i]=0;return 0;}
int unlink(const char*p){disk[id(p)]=0;return 0;}
`
const test=harness+src.slice(src.indexOf('static int do_install'),src.indexOf('// Removes only'))+`
int run(int mode){fail=mode;for(int i=0;i<9;i++)disk[i]=0;disk[0]=1;disk[2]=3;
 int status=do_install();return status*1000+disk[0]*100+disk[1]*10+disk[2];}`
fs.writeFileSync(path.join(dir,'test.c'),test)
require('child_process').execFileSync('clang',['--target=wasm32','-nostdlib','-fno-builtin','-O2','-Wl,--no-entry','-Wl,--export=run','test.c','-o','test.wasm'],{cwd:dir})
const {run}=new WebAssembly.Instance(new WebAssembly.Module(fs.readFileSync(path.join(dir,'test.wasm')))).exports
assert.equal(run(-1),999)
for(const fault of [0,2,3,4,5,13,14,15])assert.equal(run(fault),1103,'fault '+fault)
console.log('Install and eight rollback scenarios passed')
