// SPDX-License-Identifier: GPL-2.0-only
// fpvNOW's sim::Link (external/fpvnow/sim/link.h) for GDScript.
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>

#include <algorithm>
#include <chrono>
#include <optional>
#include <thread>

#include "link.h"

using namespace godot;

class FpvLink : public RefCounted {
  GDCLASS(FpvLink, RefCounted)

public:
  using Clock = std::chrono::steady_clock;
  using Ms = std::chrono::duration<double, std::milli>;
  // From here on fpvNOW is looked for, until this object goes
  void start(const String &name, bool ntsc) {
    using Standard = sim::Transmitter::Standard;
    _link.emplace(name.utf8().get_data(), ntsc ? Standard::Ntsc : Standard::Pal, 5806e6);
    _field = 0, _length = ntsc ? 1001 / 60. : 20, _need = _length;
  }
  void picture(const Ref<Image> &i) { // RGBA8
    if (!_link || !i.is_valid() || i->get_format() != Image::FORMAT_RGBA8)
      return;
    _link->picture(i->ptr(), i->get_width(), i->get_height());
    const double took = Ms(Clock::now() - _began).count();
    _need = std::min(_length, std::max(took, _need + (took - _need) * 0.003)); // (forgotten within seconds)
  }
  void signal_db(double a, double b) {
    if (_link)
      _link->signal(static_cast<float>(a), static_cast<float>(b));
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
    const auto end = Clock::now() + std::chrono::milliseconds(60);
    const bool late = _link->fields() != _field;
    while (_link->fields() == _field && Clock::now() < end)
      std::this_thread::sleep_for(std::chrono::microseconds(200));
    if (late) // (it began already: a field was missed, or nearly)
      _need = std::min(_length, _need + 1);
    else if (const double spare = _length - _need - 3; spare > 0)
      std::this_thread::sleep_for(Ms(spare));
    _began = Clock::now();
    const uint64_t was = _field;
    _field = _link->fields();
    return static_cast<int64_t>(_field - was);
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
    ClassDB::bind_method(D_METHOD("start", "name", "ntsc"), &FpvLink::start);
    ClassDB::bind_method(D_METHOD("picture", "image"), &FpvLink::picture);
    ClassDB::bind_method(D_METHOD("signal_db", "a", "b"), &FpvLink::signal_db);
    ClassDB::bind_method(D_METHOD("wide", "on"), &FpvLink::wide);
    ClassDB::bind_method(D_METHOD("wait_field"), &FpvLink::wait_field);
    ClassDB::bind_method(D_METHOD("is_there"), &FpvLink::is_there);
    ClassDB::bind_method(D_METHOD("problem"), &FpvLink::problem);
    ClassDB::bind_method(D_METHOD("need"), &FpvLink::need);
    ClassDB::bind_method(D_METHOD("sticks_each", "n", "length"), &FpvLink::sticks_each);
    ClassDB::bind_method(D_METHOD("sticks"), &FpvLink::sticks);
  }

private:
  std::optional<sim::Link> _link;
  uint64_t _field = 0;
  double _length = 20, _need = 20; // ms: a field, a frame
  Clock::time_point _began;
  double _till = 0; // s: sticks_each's
};

extern "C" GDExtensionBool GDE_EXPORT fpvnow_link_init(GDExtensionInterfaceGetProcAddress get, GDExtensionClassLibraryPtr library, GDExtensionInitialization *init) {
  godot::GDExtensionBinding::InitObject o(get, library, init);
  o.register_initializer([](ModuleInitializationLevel l) {
    if (l == MODULE_INITIALIZATION_LEVEL_SCENE)
      GDREGISTER_CLASS(FpvLink);
  });
  o.register_terminator([](ModuleInitializationLevel) {});
  o.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
  return o.init();
}
