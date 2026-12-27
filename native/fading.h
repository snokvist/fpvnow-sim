// SPDX-License-Identifier: GPL-2.0-only
// What the ground, the trees and the gates throw back comes later than what comes straight, and is added to it or taken from it:
// every few centimetres another way round, so at speed many times in each field. That is what tears a real picture; the
// distance alone only makes it noisier.
#pragma once
#include <array>
#include <cmath>
#include <complex>
#include <numbers>
#include <random>

class Fading {
public:
  static constexpr double kWave = 299792458 / 5.806e9; // m
  Fading() {
    std::mt19937 r(1);
    std::uniform_real_distribution<double> u(0, 1);
    for (auto &a : _at)
      for (Way &w : a)
        w = {2 * u(r) - 1, u(r)};
  }
  // Both antennas after `metres` more: straight and thrown back, each in dB over the noise
  std::array<float, 2> step(double metres, double straight, double thrown) {
    std::array<float, 2> out{};
    const double s = std::pow(10, straight / 20), t = std::pow(10, thrown / 20) / std::sqrt(double(kWays));
    for (size_t a = 0; a < 2; a++) {
      std::complex<double> sum = s;
      for (Way &w : _at[a]) {
        w.turn = std::fmod(w.turn + metres * w.along / kWave, 1.0);
        sum += std::polar(t, 2 * std::numbers::pi * w.turn);
      }
      out[a] = static_cast<float>(20 * std::log10(std::abs(sum) + 1e-3));
    }
    return out;
  }

private:
  static constexpr size_t kWays = 6;
  struct Way {
    double along, turn; // how much of the flight goes towards it (-1 .. 1); its phase, turns
  };
  std::array<std::array<Way, kWays>, 2> _at;
};
