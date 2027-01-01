// SPDX-License-Identifier: GPL-2.0-only
// The finished pictures in buffers that another program's display can show as they are (dmabuf, in rows): the graphics chip copies them there, the
// processor touches none. For a small board, where fetching one takes longer than a field lasts. OpenGL ES on EGL, whatever Godot draws with; both
// and GBM are looked for when they are wanted. All of it on the thread that draws.
#pragma once
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h> // (after it)
#include <dlfcn.h>
#include <fcntl.h>
#include <gbm.h>
#include <unistd.h>

#include <array>
#include <condition_variable>
#include <functional>
#include <mutex>
#include <string>
#include <thread>
#include <type_traits>
#include <utility>

class GpuPictures {
public:
  struct Buffer {
    gbm_bo *bo = nullptr;
    int fd = -1;
    uint32_t stride = 0;
    GLuint frame = 0; // the framebuffer that draws into it
    GLuint texture = 0;
    EGLImageKHR image = EGL_NO_IMAGE_KHR;
  };
  static constexpr int kSlots = 8; // (sim::Buffers')
  std::string problem;
  using Finished = std::function<void(int slot, int64_t began)>; // (began: as it was given to put())
  explicit GpuPictures(Finished finished) : _finished(std::move(finished)) {}
  ~GpuPictures() {
    {
      const std::lock_guard l(_m);
      _stop = true;
    }
    _news.notify_all();
    if (_waiter.joinable())
      _waiter.join();
  }

  // The buffers, of this size; before put(). false: it cannot be had so (problem)
  bool ready(int w, int h) { return !_failed && ((w == _w && h == _h) || make(w, h)); }
  void idle() { // until none is under way
    std::unique_lock l(_m);
    _news.wait(l, [&] { return _under_way < 0; });
  }
  // Texture `id` into the next of them; false: not (problem). wait: until it is there. Else `finished` is told on another thread once the graphics chip is
  // done with it, as the processor goes on with the next picture meanwhile; not more than one is under way
  bool put(GLuint id, int64_t began, bool wait) {
    if (_failed || !_w)
      return false;
    while (gl.GetError() != GL_NO_ERROR) { // (Godot's own, if any: not the copy's)
    }
    const int w = _w, h = _h;
    const int n = _next;
    _next = (_next + 1) % kSlots;
    const GLboolean cut = gl.IsEnabled(GL_SCISSOR_TEST);
    gl.Disable(GL_SCISSOR_TEST);
    gl.BindFramebuffer(GL_READ_FRAMEBUFFER, _from);
    gl.FramebufferTexture2D(GL_READ_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, id, 0);
    gl.BindFramebuffer(GL_DRAW_FRAMEBUFFER, _b[static_cast<size_t>(n)].frame);
    gl.BlitFramebuffer(0, 0, w, h, 0, 0, w, h, GL_COLOR_BUFFER_BIT, GL_NEAREST);
    gl.BindFramebuffer(GL_FRAMEBUFFER, 0);
    if (cut)
      gl.Enable(GL_SCISSOR_TEST);
    const EGLSyncKHR fence = wait ? EGL_NO_SYNC_KHR : _create_sync(_display, EGL_SYNC_FENCE_KHR, nullptr);
    fence == EGL_NO_SYNC_KHR ? gl.Finish() : gl.Flush();
    if (const GLenum e = gl.GetError(); e != GL_NO_ERROR) { // (this one is left out; the next one tries again)
      if (fence != EGL_NO_SYNC_KHR)
        _destroy_sync(_display, fence);
      problem = "OpenGL ES refuses the copy: " + std::to_string(e);
      return false;
    }
    if (wait)
      return true;
    if (!_waiter.joinable())
      _waiter = std::thread([this] { run(); });
    std::unique_lock l(_m);
    _news.wait(l, [&] { return _under_way < 0; });
    _under_way = n, _fence = fence, _began = began;
    _news.notify_all();
    return true;
  }
  const std::array<Buffer, kSlots> &buffers() const { return _b; }

private:
  struct {
    decltype(&glIsEnabled) IsEnabled;
    decltype(&glEnable) Enable;
    decltype(&glDisable) Disable;
    decltype(&glGenFramebuffers) GenFramebuffers;
    decltype(&glBindFramebuffer) BindFramebuffer;
    decltype(&glFramebufferTexture2D) FramebufferTexture2D;
    decltype(&glCheckFramebufferStatus) CheckFramebufferStatus;
    decltype(&glBlitFramebuffer) BlitFramebuffer;
    decltype(&glGenTextures) GenTextures;
    decltype(&glDeleteTextures) DeleteTextures;
    decltype(&glDeleteFramebuffers) DeleteFramebuffers;
    decltype(&glBindTexture) BindTexture;
    decltype(&glFinish) Finish;
    decltype(&glFlush) Flush;
    decltype(&glGetError) GetError;
    PFNGLEGLIMAGETARGETTEXTURE2DOESPROC ImageTexture;
  } gl{};
  std::array<Buffer, kSlots> _b;
  GLuint _from = 0;
  gbm_device *_gbm = nullptr;
  int _w = 0, _h = 0, _next = 0;
  bool _failed = false;
  const Finished _finished;
  EGLDisplay _display = EGL_NO_DISPLAY;
  PFNEGLCREATESYNCKHRPROC _create_sync = nullptr;
  PFNEGLCLIENTWAITSYNCKHRPROC _wait_sync = nullptr;
  PFNEGLDESTROYSYNCKHRPROC _destroy_sync = nullptr;
  std::mutex _m; // what follows
  std::condition_variable _news;
  bool _stop = false;
  int _under_way = -1;
  EGLSyncKHR _fence = EGL_NO_SYNC_KHR;
  int64_t _began = 0;
  std::thread _waiter;

  void run() { // _waiter
    std::unique_lock l(_m);
    while (_news.wait(l, [&] { return _stop || _under_way >= 0; }), _under_way >= 0) {
      const int n = _under_way;
      const EGLSyncKHR fence = _fence;
      const int64_t began = _began;
      l.unlock();
      if (fence != EGL_NO_SYNC_KHR)
        _wait_sync(_display, fence, 0, 1000000000), _destroy_sync(_display, fence);
      _finished(n, began);
      l.lock();
      _under_way = -1;
      _news.notify_all();
    }
  }

  bool fail(std::string why) {
    _failed = true, problem = std::move(why);
    return false;
  }
  template <class F> static bool find(void *lib, const char *name, F &f) { return (f = reinterpret_cast<F>(dlsym(lib, name))) != nullptr; }

  bool make(int w, int h) {
    idle(); // (another size: the ones of before stay whole as long as somebody shows them)
    void *egl = dlopen("libEGL.so.1", RTLD_NOW), *gbm = dlopen("libgbm.so.1", RTLD_NOW);
    decltype(&eglGetProcAddress) get;
    decltype(&eglGetCurrentDisplay) current;
    decltype(&gbm_create_device) create_device;
    decltype(&gbm_bo_create) create;
    decltype(&gbm_bo_get_fd) get_fd;
    decltype(&gbm_bo_get_stride) get_stride;
    decltype(&gbm_bo_destroy) destroy;
    if (!egl || !gbm || !find(egl, "eglGetProcAddress", get) || !find(egl, "eglGetCurrentDisplay", current) || !find(gbm, "gbm_create_device", create_device) ||
        !find(gbm, "gbm_bo_create", create) || !find(gbm, "gbm_bo_get_fd", get_fd) || !find(gbm, "gbm_bo_get_stride", get_stride) || !find(gbm, "gbm_bo_destroy", destroy))
      return fail("no EGL or no GBM library");
    const auto have = [&](const char *name, auto &f) { return (f = reinterpret_cast<std::remove_reference_t<decltype(f)>>(get(name))) != nullptr; };
    PFNEGLQUERYDISPLAYATTRIBEXTPROC display_attrib;
    PFNEGLQUERYDEVICESTRINGEXTPROC device_string;
    PFNEGLCREATEIMAGEKHRPROC create_image;
    PFNEGLDESTROYIMAGEKHRPROC destroy_image;
    const EGLDisplay d = _display = current();
    if (!d || !have("eglQueryDisplayAttribEXT", display_attrib) || !have("eglQueryDeviceStringEXT", device_string) || !have("eglCreateImageKHR", create_image) || !have("eglDestroyImageKHR", destroy_image) ||
        !have("glIsEnabled", gl.IsEnabled) || !have("glEnable", gl.Enable) || !have("glDisable", gl.Disable) || !have("glGenFramebuffers", gl.GenFramebuffers) ||
        !have("glBindFramebuffer", gl.BindFramebuffer) || !have("glFramebufferTexture2D", gl.FramebufferTexture2D) || !have("glBlitFramebuffer", gl.BlitFramebuffer) ||
        !have("glCheckFramebufferStatus", gl.CheckFramebufferStatus) || !have("glGenTextures", gl.GenTextures) || !have("glDeleteTextures", gl.DeleteTextures) || !have("glDeleteFramebuffers", gl.DeleteFramebuffers) || !have("glBindTexture", gl.BindTexture) ||
        !have("glFinish", gl.Finish) || !have("glFlush", gl.Flush) || !have("eglCreateSyncKHR", _create_sync) || !have("eglClientWaitSyncKHR", _wait_sync) ||
        !have("eglDestroySyncKHR", _destroy_sync) || !have("glGetError", gl.GetError) || !have("glEGLImageTargetTexture2DOES", gl.ImageTexture))
      return fail("it does not draw with EGL, or that is too old");
    // the graphics chip that draws, whichever number it has
    EGLAttrib device = 0;
    const char *node = display_attrib(d, EGL_DEVICE_EXT, &device) ? device_string(reinterpret_cast<EGLDeviceEXT>(device), EGL_DRM_RENDER_NODE_FILE_EXT) : nullptr;
    if (const int card = !_gbm && node ? open(node, O_RDWR | O_CLOEXEC) : -1; card >= 0)
      _gbm = create_device(card);
    gbm_device *g = _gbm;
    if (!g)
      return fail(std::string("no buffers from ") + (node ? node : "a graphics chip without a name"));
    while (gl.GetError() != GL_NO_ERROR) {
    }
    if (!_from)
      gl.GenFramebuffers(1, &_from);
    for (Buffer &b : _b) {
      if (b.bo)
        gl.DeleteFramebuffers(1, &b.frame), gl.DeleteTextures(1, &b.texture), destroy_image(d, b.image), close(b.fd), destroy(b.bo), b = {};
      b.bo = create(g, static_cast<uint32_t>(w), static_cast<uint32_t>(h), GBM_FORMAT_XBGR8888, GBM_BO_USE_RENDERING | GBM_BO_USE_LINEAR);
      if (!b.bo)
        return fail("no buffer in rows");
      b.fd = get_fd(b.bo), b.stride = get_stride(b.bo);
      const EGLint what[] = {EGL_WIDTH, w, EGL_HEIGHT, h, EGL_LINUX_DRM_FOURCC_EXT, GBM_FORMAT_XBGR8888, EGL_DMA_BUF_PLANE0_FD_EXT, b.fd, EGL_DMA_BUF_PLANE0_OFFSET_EXT, 0,
                             EGL_DMA_BUF_PLANE0_PITCH_EXT, static_cast<EGLint>(b.stride), EGL_NONE};
      const EGLImageKHR image = b.image = create_image(d, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, nullptr, what);
      if (!image)
        return fail("EGL does not take the buffer");
      GLuint &t = b.texture;
      gl.GenTextures(1, &t);
      gl.BindTexture(GL_TEXTURE_2D, t);
      gl.ImageTexture(GL_TEXTURE_2D, image);
      gl.BindTexture(GL_TEXTURE_2D, 0);
      gl.GenFramebuffers(1, &b.frame);
      gl.BindFramebuffer(GL_FRAMEBUFFER, b.frame);
      gl.FramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t, 0);
      const GLenum whole = gl.CheckFramebufferStatus(GL_FRAMEBUFFER);
      gl.BindFramebuffer(GL_FRAMEBUFFER, 0);
      if (whole != GL_FRAMEBUFFER_COMPLETE)
        return fail("the graphics chip does not draw into the buffer");
    }
    _w = w, _h = h;
    return true;
  }
};
