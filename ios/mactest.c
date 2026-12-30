// Desktop smoke test for the Apple arm64 engine build (KAM_TARGET=darwin): boots libkamcore.dylib in a GLUT window.
// Not the iPad host; it only proves the engine runs on Darwin before a device is involved.
// Usage: mactest <data dir> [selftest mode] [frames before exit]
// With KAM_STDIN=1 it is driven line by line from stdin: "tap X Y", "right X Y", "move X Y", "wheel STEPS X Y", "key VK", "shot FILE.ppm", "quit"
// KAM_SIZE=2266x1488 KAM_DENSITY=2 gives the pixels and interface size of an iPad mini, also on a smaller screen
#define GL_SILENCE_DEPRECATION
#include <GLUT/glut.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef struct {
  void (*ShowMessage)(const char *, const char *);
  void (*ClipboardSet)(const char *);
  const char *(*ClipboardGet)(void);
  void (*OpenURL)(const char *);
  void (*Quit)(void);
  void (*PlayVideo)(const char *, int, int);
  void (*StopVideo)(void);
} kam_host_callbacks;

extern void kam_set_callbacks(kam_host_callbacks *cb);
extern int kam_init(const char *dataDir, int width, int height);
extern void kam_frame(void);
extern void kam_set_ui_density(float density);
extern void kam_resize(int width, int height);
extern void kam_mouse(int action, int button, int x, int y);
extern void kam_touch(int action, int count, float x0, float y0, float x1, float y1);
extern void kam_key(int action, int vk, int shift);
extern void kam_wheel(int steps, int x, int y);
extern void kam_video_finished(void);
extern void kam_selftest(const char *mode);
extern void kam_open_all_missions(void);

static const char *g_selftest;
static int g_frames, g_max_frames, g_stdin, g_w = 1280, g_h = 800;
static GLuint g_fbo;

static void cb_msg(const char *t, const char *x) { fprintf(stderr, "MESSAGE %s: %s\n", t, x); }
static void cb_clip_set(const char *t) { (void)t; }
static const char *cb_clip_get(void) { return ""; }
static void cb_url(const char *u) { fprintf(stderr, "URL %s\n", u); }
static void cb_quit(void) { exit(0); }
static void cb_video(const char *p, int v, int s) { (void)v; (void)s; fprintf(stderr, "VIDEO %s (skipped)\n", p); kam_video_finished(); }
static void cb_video_stop(void) {}

// No window is larger than the screen. Then the game draws into a buffer of the wanted size, and the window stays black
static void draw_off_screen(void) {
  GLuint rb[2];
  glGenFramebuffersEXT(1, &g_fbo);
  glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, g_fbo);
  glGenRenderbuffersEXT(2, rb);
  glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, rb[0]);
  glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_RGBA8, g_w, g_h);
  glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_RENDERBUFFER_EXT, rb[0]);
  glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, rb[1]);
  glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_DEPTH24_STENCIL8_EXT, g_w, g_h);
  glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_DEPTH_ATTACHMENT_EXT, GL_RENDERBUFFER_EXT, rb[1]);
  glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_STENCIL_ATTACHMENT_EXT, GL_RENDERBUFFER_EXT, rb[1]);
}

static void shot(const char *path) {
  int w = g_fbo ? g_w : glutGet(GLUT_WINDOW_WIDTH), h = g_fbo ? g_h : glutGet(GLUT_WINDOW_HEIGHT);
  unsigned char *px = malloc((size_t)w * h * 3);
  FILE *f = fopen(path, "wb");
  if (px && f) {
    glPixelStorei(GL_PACK_ALIGNMENT, 1);
    glReadPixels(0, 0, w, h, GL_RGB, GL_UNSIGNED_BYTE, px);
    fprintf(f, "P6 %d %d 255\n", w, h);
    for (int y = h - 1; y >= 0; y--) fwrite(px + (size_t)y * w * 3, 3, w, f);
  }
  if (f) fclose(f);
  free(px);
  fprintf(stderr, "SHOT %s\n", path);
}

// One command per 4 frames, so that the engine sees press and release in separate frames
static void drive(void) {
  static char buf[4096];
  static int len, up_button = -1, up_x, up_y;
  if (g_frames % 4) return;
  if (up_button >= 0) { kam_mouse(2, up_button, up_x, up_y); up_button = -1; return; }
  int n = (int)read(0, buf + len, sizeof buf - 1 - len);
  if (n > 0) len += n;
  buf[len] = 0;
  char *nl = strchr(buf, '\n'), arg[1024];
  float t[6];
  if (!nl) return;
  *nl = 0;
  int x, y, steps;
  if (sscanf(buf, "tap %d %d", &x, &y) == 2 || sscanf(buf, "right %d %d", &x, &y) == 2) {
    up_button = buf[0] == 'r'; up_x = x; up_y = y;
    kam_mouse(1, 0, x, y);
    kam_mouse(0, up_button, x, y);
  } else if (sscanf(buf, "move %d %d", &x, &y) == 2) kam_mouse(1, 0, x, y);
  else if (sscanf(buf, "wheel %d %d %d", &steps, &x, &y) == 3) kam_wheel(steps, x, y);
  else if (sscanf(buf, "key %d", &x) == 1) { kam_key(0, x, 0); kam_key(1, x, 0); }
  else if (sscanf(buf, "shot %1023[^\n]", arg) == 1) shot(arg);
  // "down X Y", any number of "move X Y" and "up X Y" drag the mouse
  else if (sscanf(buf, "down %d %d", &x, &y) == 2) { kam_mouse(1, 0, x, y); kam_mouse(0, 0, x, y); }
  else if (sscanf(buf, "up %d %d", &x, &y) == 2) kam_mouse(2, 0, x, y);
  // "touch ACTION FINGERS X0 Y0 X1 Y1" as the iPad sends it: 0 down, 1 move, 2 up, 3 cancel, 5 second finger down, 6 second finger up
  else if (sscanf(buf, "touch %f %f %f %f %f %f", t, t + 1, t + 2, t + 3, t + 4, t + 5) == 6) kam_touch((int)t[0], (int)t[1], t[2], t[3], t[4], t[5]);
  else if (!strcmp(buf, "quit")) exit(0);
  else fprintf(stderr, "unknown command: %s\n", buf);
  len -= (int)(nl + 1 - buf);
  memmove(buf, nl + 1, len);
}

static void display(void) {
  kam_frame();
  if (g_stdin) drive();
  glutSwapBuffers();
  g_frames++;
  if (g_frames == 120 && g_selftest) kam_selftest(g_selftest);
  if (g_max_frames && g_frames >= g_max_frames) exit(0);
}
static void idle(void) { glutPostRedisplay(); }
static void reshape(int w, int h) {
  if (!g_frames && (w < g_w || h < g_h)) draw_off_screen();
  if (!g_fbo) kam_resize(w, h);
}
static void mouse(int button, int state, int x, int y) {
  kam_mouse(state == GLUT_DOWN ? 0 : 2, button == GLUT_RIGHT_BUTTON ? 1 : 0, x, y);
}
static void motion(int x, int y) { kam_mouse(1, 0, x, y); }

int main(int argc, char **argv) {
  glutInit(&argc, argv);
  if (argc < 2) { fprintf(stderr, "usage: mactest <data dir> [selftest mode] [frames]\n"); return 2; }
  g_selftest = argc > 2 && argv[2][0] ? argv[2] : NULL;
  g_max_frames = argc > 3 ? atoi(argv[3]) : 0;
  g_stdin = getenv("KAM_STDIN") != NULL;
  if (g_stdin) fcntl(0, F_SETFL, O_NONBLOCK);
  glutInitDisplayMode(GLUT_DOUBLE | GLUT_RGBA | GLUT_DEPTH | GLUT_STENCIL);
  if (getenv("KAM_SIZE")) sscanf(getenv("KAM_SIZE"), "%dx%d", &g_w, &g_h);
  if (getenv("KAM_DENSITY")) kam_set_ui_density((float)atof(getenv("KAM_DENSITY")));
  glutInitWindowSize(g_w, g_h);
  glutCreateWindow("KaM Remake engine smoke test");
  static kam_host_callbacks cb = {cb_msg, cb_clip_set, cb_clip_get, cb_url, cb_quit, cb_video, cb_video_stop};
  kam_set_callbacks(&cb);
  if (getenv("KAM_ALL_MISSIONS")) kam_open_all_missions();
  if (!kam_init(argv[1], g_w, g_h)) { fprintf(stderr, "kam_init failed\n"); return 1; }
  glutDisplayFunc(display);
  glutIdleFunc(idle);
  glutReshapeFunc(reshape);
  glutMouseFunc(mouse);
  glutMotionFunc(motion);
  glutPassiveMotionFunc(motion);
  glutMainLoop();
  return 0;
}
