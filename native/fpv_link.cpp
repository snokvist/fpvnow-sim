// SPDX-License-Identifier: GPL-2.0-only
// fpvNOW's sim::Link (external/fpvnow/sim/link.h) for GDScript.
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>

#include <dlfcn.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdlib>
#include <cstring>
#include <optional>
#include <thread>

#include "fading.h"
#include "gpu_pictures.h"
#include "link.h"

using namespace godot;

class FpvLink : public RefCounted {
  GDCLASS(FpvLink, RefCounted)

public:
  using Clock = std::chrono::steady_clock;
  using Ms = std::chrono::duration<double, std::milli>;
  // From here on fpvNOW is looked for, until this object goes. plain: it gets the pictures as they are, no signal
  void start(const String &name, bool ntsc, bool plain) {
    using Standard = sim::Transmitter::Standard;
    _gpu.idle(), _told = Vector2i(); // (its thread uses the link)
    _link.emplace(name.utf8().get_data(), ntsc ? Standard::Ntsc : Standard::Pal, 5806e6, sim::kSocket, [this, fading = Fading()]() mutable { return fading.step(_speed * sim::Link::kBank, _straight, _thrown); }, plain);
    _field = 0, _length = ntsc ? 1001 / 60. : 20, _need = _length;
  }
  void picture(const Ref<Image> &i) { // RGBA8
    if (!_link || !i.is_valid() || i->get_format() != Image::FORMAT_RGBA8)
      return;
    _link->picture(i->ptr(), i->get_width(), i->get_height());
    taken();
  }
  // The same of a texture of OpenGL's, on the thread that draws: straight to where it is sent from. false: it cannot be had so
  bool texture(int64_t id, Vector2i size) {
    using Bind = void (*)(unsigned, unsigned);
    using Get = void (*)(unsigned, int, unsigned, unsigned, void *);
    using Say = const char *(*)(unsigned);
    static void *gl = dlopen("libGL.so.1", RTLD_NOW | RTLD_NOLOAD); // (Godot's, if that is what it draws with)
    static const auto bind = reinterpret_cast<Bind>(gl ? dlsym(gl, "glBindTexture") : nullptr);
    static const auto get = reinterpret_cast<Get>(gl ? dlsym(gl, "glGetTexImage") : nullptr);
    static const auto say = reinterpret_cast<Say>(gl ? dlsym(gl, "glGetString") : nullptr);
    if (!_link || !id || !bind || !get || !say)
      return false;
    const char *version = say(0x1F02); // GL_VERSION; none: another thread draws. OpenGL ES, which Godot falls back to, has no glGetTexImage
    if (!version || std::strncmp(version, "OpenGL ES", 9) == 0)
      return false;
    constexpr unsigned k2d = 0x0DE1, kRgba = 0x1908, kByte = 0x1401; // GL_TEXTURE_2D, GL_RGBA, GL_UNSIGNED_BYTE
    bind(k2d, static_cast<unsigned>(id));
    _link->picture(size.x, size.y, [&](uint8_t *to) { get(k2d, 0, kRgba, kByte, to); });
    bind(k2d, 0);
    taken();
    return true;
  }
  // For start()'s plain: a texture of OpenGL ES's, which the graphics chip itself puts where fpvNOW can show it (gpu_pictures.h). On the thread that draws,
  // which goes on meanwhile; wait: not before it is there (and fpvNOW is not told). false: it cannot be had so, give_problem() says why
  bool give(int64_t id, Vector2i size, bool wait) {
    if (!_link || !id)
      return false;
    if (!_gpu.ready(size.x, size.y))
      return false;
    if (wait)
      return _gpu.put(static_cast<unsigned>(id), 0, true);
    if (size != _told) {
      sim::Buffers b{};
      std::array<int, sim::Buffers::kSlots> fds{};
      static_assert(sim::Buffers::kSlots == GpuPictures::kSlots);
      for (size_t i = 0; i < fds.size(); i++)
        fds[i] = _gpu.buffers()[i].fd;
      b.width = size.x, b.height = size.y, b.format = GBM_FORMAT_XBGR8888, b.stride = _gpu.buffers()[0].stride;
      _link->buffers(b, fds), _told = size;
    }
    const bool ok = _gpu.put(static_cast<unsigned>(id), _began.time_since_epoch().count(), false);
    if (const double took = _took; took > 0)
      taken(took); // (the one before: this one is not there yet)
    return ok;
  }
  String give_problem() const { return String::utf8(_gpu.problem.c_str()); }
  // The signal over the noise, dB: what comes straight and what is thrown back (fading.h); the quad's speed, m/s
  void air(double straight, double thrown, double speed) { _straight = straight, _thrown = thrown, _speed = speed; }
  // What the mixer made since the last call, for fpvNOW's recording
  void sound(const PackedVector2Array &a, double rate) {
    static_assert(sizeof(Vector2) == 2 * sizeof(float));
    if (_link && !a.is_empty())
      _link->sound(reinterpret_cast<const float *>(a.ptr()), static_cast<size_t>(a.size()), static_cast<uint32_t>(rate));
  }
  void wide(bool w) {
    if (_link)
      _link->wide(w);
  }
  // Until the next field begins, and on until there is just time for a frame before the one after: a picture that is ready
  // sooner only waits, and its sticks with it. How many have begun since the last call, 0: none within 60 ms (nobody receives)
  int64_t wait_field() {
    if (!_link)
      return 0;
    const bool late = _link->fields() != _field;
    _link->wait_field(_field, Clock::now() + std::chrono::milliseconds(60));
    if (late) // (it began already: a field was missed, or nearly)
      _need = std::min(_length, _need + 1);
    else if (const double spare = _length - _need - 3; spare > 0)
      std::this_thread::sleep_for(Ms(spare));
    _began = Clock::now();
    const uint64_t was = _field;
    _field = _link->fields();
    return static_cast<int64_t>(_field - was);
  }
  // An X11 window off the screen, as if it were not there: it still draws. (Godot cannot hide its first one, and minimised it draws nothing)
  static void withdraw(int64_t display, int64_t window) {
    void *x = display && window ? dlopen("libX11.so.6", RTLD_NOW) : nullptr;
    if (!x)
      return;
    const auto call = reinterpret_cast<int (*)(void *, unsigned long, int)>(dlsym(x, "XWithdrawWindow"));
    const auto flush = reinterpret_cast<int (*)(void *)>(dlsym(x, "XFlush"));
    if (call && flush)
      call(reinterpret_cast<void *>(display), static_cast<unsigned long>(window), 0), flush(reinterpret_cast<void *>(display));
  }
  bool is_there() const { return _link && _link->connected(); }
  String problem() const { return _link ? String::utf8(_link->problem().c_str()) : String(); }
  double need() const { return _need; } // ms, what a frame takes: the longest of late
  // The sticks of each of the n steps, of `length` s each, since the last call, as they were at its own time, in steady_clock's: roll, pitch, throttle, yaw, armed
  PackedFloat32Array sticks_each(int n, double length) {
    PackedFloat32Array a;
    a.resize(5 * n);
    if (!n)
      return a;
    const double now = Ms(Clock::now().time_since_epoch()).count() / 1e3;
    if (now - _till > 2 * length * n) // (it stood still: the last of them)
      _till = now - length * n;
    for (int i = 0; i < n; i++) {
      const sim::Sticks s = _link ? _link->sticks(_till + (now - _till) * (i + 1) / n) : sim::Sticks{};
      for (int c = 0; c < 4; c++)
        a[5 * i + c] = s.ch[static_cast<size_t>(c)];
      a[5 * i + 4] = s.armed;
    }
    _till = now;
    return a;
  }
  // 16 channels from -1 to 1, then 1 when the radio is heard and 1 when it is armed
  PackedFloat32Array sticks() const {
    PackedFloat32Array a;
    a.resize(18);
    const sim::Sticks s = _link ? _link->sticks() : sim::Sticks{};
    for (int c = 0; c < 16; c++)
      a[c] = s.ch[static_cast<size_t>(c)];
    a[16] = s.heard, a[17] = s.armed;
    return a;
  }

protected:
  static void _bind_methods() {
    ClassDB::bind_method(D_METHOD("start", "name", "ntsc", "plain"), &FpvLink::start);
    ClassDB::bind_method(D_METHOD("picture", "image"), &FpvLink::picture);
    ClassDB::bind_method(D_METHOD("texture", "id", "size"), &FpvLink::texture);
    ClassDB::bind_method(D_METHOD("give", "id", "size", "wait"), &FpvLink::give);
    ClassDB::bind_method(D_METHOD("give_problem"), &FpvLink::give_problem);
    ClassDB::bind_method(D_METHOD("air", "straight", "thrown", "speed"), &FpvLink::air);
    ClassDB::bind_method(D_METHOD("sound", "frames", "rate"), &FpvLink::sound);
    ClassDB::bind_method(D_METHOD("wide", "on"), &FpvLink::wide);
    ClassDB::bind_method(D_METHOD("wait_field"), &FpvLink::wait_field);
    ClassDB::bind_static_method("FpvLink", D_METHOD("withdraw", "display", "window"), &FpvLink::withdraw);
    ClassDB::bind_method(D_METHOD("is_there"), &FpvLink::is_there);
    ClassDB::bind_method(D_METHOD("problem"), &FpvLink::problem);
    ClassDB::bind_method(D_METHOD("need"), &FpvLink::need);
    ClassDB::bind_method(D_METHOD("sticks_each", "n", "length"), &FpvLink::sticks_each);
    ClassDB::bind_method(D_METHOD("sticks"), &FpvLink::sticks);
  }

private:
  void taken() { taken(Ms(Clock::now() - _began).count()); }
  void taken(double took) {
    _need = std::min(_length, std::max(took, _need + (took - _need) * 0.003)); // (forgotten within seconds)
  }
  uint64_t _field = 0;
  double _length = 20, _need = 20; // ms: a field, a frame
  Clock::time_point _began;
  double _till = 0; // s: sticks_each's
  std::atomic<double> _straight{40}, _thrown{0}, _speed{0};
  std::optional<sim::Link> _link; // (it ends before what its thread uses)
  Vector2i _told; // the size of the pictures whose buffers _link knows
  std::atomic<double> _took{0}; // ms, give()'s last picture from its field's beginning until it was finished
  GpuPictures _gpu{[this](int slot, int64_t began) {
    _link->finished(static_cast<uint32_t>(slot));
    _took = Ms(Clock::now().time_since_epoch() - Clock::duration(began)).count();
  }}; // (last: its thread uses the link)
};

extern "C" GDExtensionBool GDE_EXPORT fpvnow_link_init(GDExtensionInterfaceGetProcAddress get, GDExtensionClassLibraryPtr library, GDExtensionInitialization *init) {
#ifdef __x86_64__
  // Before OpenGL starts: Mesa would hand its work on to two threads of its own, for which the game waits some times in each frame. With busy cores
  // each of them has to wait for its turn first: 0.5 ms a frame, 0.8 of the slowest. (What the user has set stays)
  setenv("mesa_glthread", "false", 0), setenv("GALLIUM_THREAD", "0", 0);
#endif
  godot::GDExtensionBinding::InitObject o(get, library, init);
  o.register_initializer([](ModuleInitializationLevel l) {
    if (l == MODULE_INITIALIZATION_LEVEL_SCENE)
      GDREGISTER_CLASS(FpvLink);
  });
  o.register_terminator([](ModuleInitializationLevel) {});
  o.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
  return o.init();
}
