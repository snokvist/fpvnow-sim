// SPDX-License-Identifier: GPL-2.0-only
// fpvNOW's sim::Link (external/fpvnow/sim/link.h) for GDScript.
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>

#include <chrono>
#include <optional>
#include <thread>

#include "link.h"

using namespace godot;

class FpvLink : public RefCounted {
  GDCLASS(FpvLink, RefCounted)

public:
  // From here on fpvNOW is looked for, until this object goes. socket: "" for the usual one
  void start(const String &name, bool ntsc, const String &socket) {
    using Standard = sim::Transmitter::Standard;
    _link.reset();
    _link.emplace(name.utf8().get_data(), ntsc ? Standard::Ntsc : Standard::Pal, 5806e6, socket.is_empty() ? std::string(sim::kSocket) : std::string(socket.utf8().get_data()));
    _field = 0;
  }
  void picture(const Ref<Image> &i) { // RGBA8
    if (_link && i.is_valid() && i->get_format() == Image::FORMAT_RGBA8)
      _link->picture(i->ptr(), i->get_width(), i->get_height());
  }
  void signal_db(double a, double b) {
    if (_link)
      _link->signal(static_cast<float>(a), static_cast<float>(b));
  }
  void wide(bool w) {
    if (_link)
      _link->wide(w);
  }
  // Until the next field begins: how many have since the last call, 0: none within 60 ms (nobody receives)
  int64_t wait_field() {
    if (!_link)
      return 0;
    const auto end = std::chrono::steady_clock::now() + std::chrono::milliseconds(60);
    while (_link->fields() == _field && std::chrono::steady_clock::now() < end)
      std::this_thread::sleep_for(std::chrono::microseconds(200));
    const uint64_t was = _field;
    _field = _link->fields();
    return static_cast<int64_t>(_field - was);
  }
  bool is_there() const { return _link && _link->connected(); }
  String problem() const { return _link ? String::utf8(_link->problem().c_str()) : String(); }
  int64_t late() const { return _link ? static_cast<int64_t>(_link->late()) : 0; }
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
    ClassDB::bind_method(D_METHOD("start", "name", "ntsc", "socket"), &FpvLink::start);
    ClassDB::bind_method(D_METHOD("picture", "image"), &FpvLink::picture);
    ClassDB::bind_method(D_METHOD("signal_db", "a", "b"), &FpvLink::signal_db);
    ClassDB::bind_method(D_METHOD("wide", "on"), &FpvLink::wide);
    ClassDB::bind_method(D_METHOD("wait_field"), &FpvLink::wait_field);
    ClassDB::bind_method(D_METHOD("is_there"), &FpvLink::is_there);
    ClassDB::bind_method(D_METHOD("problem"), &FpvLink::problem);
    ClassDB::bind_method(D_METHOD("late"), &FpvLink::late);
    ClassDB::bind_method(D_METHOD("sticks"), &FpvLink::sticks);
  }

private:
  std::optional<sim::Link> _link;
  uint64_t _field = 0;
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
