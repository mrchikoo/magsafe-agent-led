// ledctl - drive the MagSafe 3 LED through the SMC key "ACLC".
//
//   ledctl get              print the current LED value
//   ledctl set <0-255>      write a raw LED value (needs root)
//   ledctl daemon <dir>     blink the LED from agent state files in <dir> (needs root)
//
// State files in <dir> (written by scripts/hook.sh):
//   <session>.main          the session is working            (1 agent)
//   <session>.sub.<id>      a subagent is working             (1 agent each)
//   <session>.done          the session waits for your prompt
// Files older than 30 min (working) / 2 h (done) are ignored.
// <dir>/.config holds "1" or "0" and is written by the menu bar app to enable/disable the LED.

#include <dirent.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#include <IOKit/IOKitLib.h>

// LED values observed on a MacBook Air (M4). Anything else is unverified.
enum { LED_AUTO = 0, LED_OFF = 1, LED_GREEN = 3, LED_AMBER = 4 };

enum { MAX_BLINK_HZ = 5, STALE_WORKING_S = 1800, STALE_DONE_S = 7200 };
static const double DONE_HALF_PERIOD_S = 0.35;

// ---- AppleSMC user-client plumbing --------------------------------------------------------
typedef struct { char major, minor, build, reserved[1]; UInt16 release; } Vers;
typedef struct { UInt16 version, length; UInt32 cpuP, gpuP, memP; } PLimit;
typedef struct { UInt32 dataSize, dataType; UInt8 dataAttributes; } KeyInfo;
typedef struct {
  UInt32 key; Vers vers; PLimit pl; KeyInfo keyInfo;
  UInt8 result, status, data8; UInt32 data32; UInt8 bytes[32];
} SMCData;

enum { SMC_READ = 5, SMC_WRITE = 6, SMC_KEYINFO = 9, SMC_SELECTOR = 2 };

static io_connect_t smc;
static KeyInfo led_info;

static UInt32 fourcc(const char *s) { return (s[0] << 24) | (s[1] << 16) | (s[2] << 8) | s[3]; }

static int smc_call(const SMCData *in, SMCData *out) {
  size_t size = sizeof *out;
  return IOConnectCallStructMethod(smc, SMC_SELECTOR, in, sizeof *in, out, &size);
}

static int smc_open(void) {
  io_service_t svc = IOServiceGetMatchingService(0, IOServiceMatching("AppleSMC"));
  if (!svc || IOServiceOpen(svc, mach_task_self(), 0, &smc) != KERN_SUCCESS) return -1;
  SMCData in = {0}, out = {0};
  in.key = fourcc("ACLC"); in.data8 = SMC_KEYINFO;
  if (smc_call(&in, &out) || out.result) return -1;   // key missing: no MagSafe LED on this Mac
  led_info = out.keyInfo;
  return 0;
}

static int led_set(UInt8 value) {
  SMCData in = {0}, out = {0};
  in.key = fourcc("ACLC"); in.keyInfo = led_info; in.data8 = SMC_WRITE; in.bytes[0] = value;
  return smc_call(&in, &out) || out.result;
}

static int led_get(void) {
  SMCData in = {0}, out = {0};
  in.key = fourcc("ACLC"); in.keyInfo.dataSize = led_info.dataSize; in.data8 = SMC_READ;
  if (smc_call(&in, &out) || out.result) return -1;
  return out.bytes[0];
}

// ---- daemon -------------------------------------------------------------------------------
static volatile sig_atomic_t stop;
static void on_signal(int sig) { (void)sig; stop = 1; }

static double now_s(void) {
  struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec + t.tv_nsec / 1e9;
}

static int has_suffix(const char *s, const char *suffix) {
  size_t n = strlen(s), m = strlen(suffix);
  return n > m && !strcmp(s + n - m, suffix);
}

static void scan_state(const char *dir, int *working, int *done) {
  *working = *done = 0;
  DIR *d = opendir(dir);
  if (!d) return;
  time_t t = time(NULL);
  for (struct dirent *e; (e = readdir(d));) {
    if (e->d_name[0] == '.') continue;
    char path[1024]; snprintf(path, sizeof path, "%s/%s", dir, e->d_name);
    struct stat st;
    if (lstat(path, &st) || !S_ISREG(st.st_mode)) continue;
    long age = (long)(t - st.st_mtime);
    if (has_suffix(e->d_name, ".done")) { if (age < STALE_DONE_S) (*done)++; }
    else if ((has_suffix(e->d_name, ".main") || strstr(e->d_name, ".sub.")) && age < STALE_WORKING_S) (*working)++;
  }
  closedir(d);
}

static int read_enabled(const char *dir) {
  char path[1100]; snprintf(path, sizeof path, "%s/.config", dir);
  int enabled = 1;
  FILE *f = fopen(path, "r");
  if (f) { if (fscanf(f, "%d", &enabled) != 1) enabled = 1; fclose(f); }
  return enabled != 0;
}

static int run_daemon(const char *dir) {
  mkdir(dir, 0777); chmod(dir, 01777);   // /tmp is wiped at boot; hooks need this folder
  signal(SIGTERM, on_signal); signal(SIGINT, on_signal);

  int working = 0, done = 0, enabled = 1, phase = 0, current = -1;
  double last_scan = 0, last_flip = 0;
  while (!stop) {
    double t = now_s();
    if (t - last_scan > 0.2) { scan_state(dir, &working, &done); enabled = read_enabled(dir); last_scan = t; }

    int want;
    if (!enabled) {
      want = LED_AUTO;
    } else if (working > 0) {                 // N agents -> N amber blinks per second
      int hz = working > MAX_BLINK_HZ ? MAX_BLINK_HZ : working;
      if (t - last_flip >= 0.5 / hz) { phase ^= 1; last_flip = t; }
      want = phase ? LED_AMBER : LED_OFF;
    } else if (done > 0) {                    // finished: green blink until the next prompt
      if (t - last_flip >= DONE_HALF_PERIOD_S) { phase ^= 1; last_flip = t; }
      want = phase ? LED_GREEN : LED_OFF;
    } else {
      want = LED_AUTO;                        // hand the LED back to macOS
    }
    if (want != current) { led_set(want); current = want; }
    usleep(10000);
  }
  led_set(LED_AUTO);
  return 0;
}

int main(int argc, char **argv) {
  if (argc < 2) { fprintf(stderr, "usage: ledctl get | set <0-255> | daemon <dir>\n"); return 2; }
  if (smc_open()) { fprintf(stderr, "ledctl: no MagSafe LED key (ACLC) on this Mac\n"); return 1; }
  if (!strcmp(argv[1], "get")) { int v = led_get(); if (v < 0) return 1; printf("%d\n", v); return 0; }
  if (!strcmp(argv[1], "set") && argc > 2) {
    if (led_set((UInt8)atoi(argv[2]))) { fprintf(stderr, "ledctl: write failed (run as root)\n"); return 1; }
    return 0;
  }
  if (!strcmp(argv[1], "daemon") && argc > 2) return run_daemon(argv[2]);
  fprintf(stderr, "usage: ledctl get | set <0-255> | daemon <dir>\n");
  return 2;
}
