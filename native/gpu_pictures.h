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
#include <string>
#include <type_traits>
#include <utility>

class GpuPictures {
public:
  struct Buffer {
    gbm_bo *bo = nullptr;
    int fd = -1;
    uint32_t stride = 0;
    GLuint frame = 0; // the framebuffer that draws into it
  };
  static constexpr int kSlots = 4;
  std::string problem;

  // Texture `id` into the next buffer: which one; -1: it cannot be had so (problem)
  int put(GLuint id, int w, int h) {
    if (_failed || ((w != _w || h != _h) && !make(w, h)))
      return -1;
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
    gl.Finish();
    if (const GLenum e = gl.GetError(); e != GL_NO_ERROR)
      return fail("OpenGL ES refuses the copy: " + std::to_string(e));
    return n;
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
    decltype(&glBindTexture) BindTexture;
    decltype(&glFinish) Finish;
    decltype(&glGetError) GetError;
    PFNGLEGLIMAGETARGETTEXTURE2DOESPROC ImageTexture;
  } gl{};
  std::array<Buffer, kSlots> _b;
  GLuint _from = 0;
  int _w = 0, _h = 0, _next = 0;
  bool _failed = false;

  int fail(std::string why) {
    _failed = true, problem = std::move(why);
    return -1;
  }
  template <class F> static bool find(void *lib, const char *name, F &f) { return (f = reinterpret_cast<F>(dlsym(lib, name))) != nullptr; }

  bool make(int w, int h) {
    if (_w) // (a board's camera keeps its lines until the game ends)
      return fail("another size of picture") >= 0;
    void *egl = dlopen("libEGL.so.1", RTLD_NOW), *gbm = dlopen("libgbm.so.1", RTLD_NOW);
    decltype(&eglGetProcAddress) get;
    decltype(&eglGetCurrentDisplay) current;
    decltype(&gbm_create_device) create_device;
    decltype(&gbm_bo_create) create;
    decltype(&gbm_bo_get_fd) get_fd;
    decltype(&gbm_bo_get_stride) get_stride;
    if (!egl || !gbm || !find(egl, "eglGetProcAddress", get) || !find(egl, "eglGetCurrentDisplay", current) || !find(gbm, "gbm_create_device", create_device) ||
        !find(gbm, "gbm_bo_create", create) || !find(gbm, "gbm_bo_get_fd", get_fd) || !find(gbm, "gbm_bo_get_stride", get_stride))
      return fail("no EGL or no GBM library") >= 0;
    const auto have = [&](const char *name, auto &f) { return (f = reinterpret_cast<std::remove_reference_t<decltype(f)>>(get(name))) != nullptr; };
    PFNEGLQUERYDISPLAYATTRIBEXTPROC display_attrib;
    PFNEGLQUERYDEVICESTRINGEXTPROC device_string;
    PFNEGLCREATEIMAGEKHRPROC create_image;
    const EGLDisplay d = current();
    if (!d || !have("eglQueryDisplayAttribEXT", display_attrib) || !have("eglQueryDeviceStringEXT", device_string) || !have("eglCreateImageKHR", create_image) ||
        !have("glIsEnabled", gl.IsEnabled) || !have("glEnable", gl.Enable) || !have("glDisable", gl.Disable) || !have("glGenFramebuffers", gl.GenFramebuffers) ||
        !have("glBindFramebuffer", gl.BindFramebuffer) || !have("glFramebufferTexture2D", gl.FramebufferTexture2D) || !have("glBlitFramebuffer", gl.BlitFramebuffer) ||
        !have("glCheckFramebufferStatus", gl.CheckFramebufferStatus) || !have("glGenTextures", gl.GenTextures) || !have("glBindTexture", gl.BindTexture) ||
        !have("glFinish", gl.Finish) || !have("glGetError", gl.GetError) || !have("glEGLImageTargetTexture2DOES", gl.ImageTexture))
      return fail("it does not draw with EGL, or that is too old") >= 0;
    // the graphics chip that draws, whichever number it has
    EGLAttrib device = 0;
    const char *node = display_attrib(d, EGL_DEVICE_EXT, &device) ? device_string(reinterpret_cast<EGLDeviceEXT>(device), EGL_DRM_RENDER_NODE_FILE_EXT) : nullptr;
    const int card = node ? open(node, O_RDWR | O_CLOEXEC) : -1;
    gbm_device *g = card >= 0 ? create_device(card) : nullptr;
    if (!g)
      return fail(std::string("no buffers from ") + (node ? node : "a graphics chip without a name")) >= 0;
    while (gl.GetError() != GL_NO_ERROR) {
    }
    gl.GenFramebuffers(1, &_from);
    for (Buffer &b : _b) {
      b.bo = create(g, static_cast<uint32_t>(w), static_cast<uint32_t>(h), GBM_FORMAT_XBGR8888, GBM_BO_USE_RENDERING | GBM_BO_USE_LINEAR);
      if (!b.bo)
        return fail("no buffer in rows") >= 0;
      b.fd = get_fd(b.bo), b.stride = get_stride(b.bo);
      const EGLint what[] = {EGL_WIDTH, w, EGL_HEIGHT, h, EGL_LINUX_DRM_FOURCC_EXT, GBM_FORMAT_XBGR8888, EGL_DMA_BUF_PLANE0_FD_EXT, b.fd, EGL_DMA_BUF_PLANE0_OFFSET_EXT, 0,
                             EGL_DMA_BUF_PLANE0_PITCH_EXT, static_cast<EGLint>(b.stride), EGL_NONE};
      const EGLImageKHR image = create_image(d, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, nullptr, what);
      if (!image)
        return fail("EGL does not take the buffer") >= 0;
      GLuint t = 0;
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
        return fail("the graphics chip does not draw into the buffer") >= 0;
    }
    _w = w, _h = h;
    return true;
  }
};
