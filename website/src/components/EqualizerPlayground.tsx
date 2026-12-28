"use client";

import { useState } from "react";

const BANDS = ["31", "63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"];
const PRESETS: Record<string, number[]> = {
  Perfect: [3.5, 4.0, 2.0, -1.5, -0.5, 1.0, 2.5, 3.0, 3.5, 4.0],
  "U-Curve": [4.5, 3.5, 1.0, -1.5, -2.5, -2.0, 0.5, 2.5, 4.0, 4.5],
  "V-Shape": [5.0, 3.5, 0.5, -2.5, -3.5, -2.0, 1.0, 3.5, 4.5, 5.0],
  Acoustic: [1.5, 2.0, 1.5, 0.5, 1.0, 1.5, 2.5, 3.0, 2.0, 1.5],
  Flat: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
};

export function EqualizerPlayground() {
  const [activePreset, setActivePreset] = useState<string>("Perfect");
  const [gains, setGains] = useState<number[]>(PRESETS.Perfect);

  const selectPreset = (name: string) => {
    setActivePreset(name);
    setGains(PRESETS[name]);
  };

  return (
    <div className="glass-card rounded-3xl p-6">
      <div className="mb-5 flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-lg font-bold text-white">10-Band Equalizer</h3>
          <p className="text-xs text-white/60">Try Pulse&apos;s real-time EQ presets</p>
        </div>
        <div className="flex flex-wrap gap-2">
          {Object.keys(PRESETS).map((preset) => (
            <button
              key={preset}
              type="button"
              onClick={() => selectPreset(preset)}
              className={`rounded-full px-3.5 py-1 text-xs font-semibold transition ${
                activePreset === preset
                  ? "border border-pulseSoft/60 bg-pulseViolet/30 text-pulseSoft"
                  : "border border-white/10 bg-white/5 text-white/65 hover:text-white"
              }`}
            >
              {preset}
            </button>
          ))}
        </div>
      </div>

      <div className="grid grid-cols-10 gap-2 pt-2">
        {BANDS.map((band, idx) => {
          const val = gains[idx];
          const pct = ((val + 6) / 12) * 100;
          return (
            <div key={band} className="flex flex-col items-center gap-2">
              <span className="text-[10px] font-semibold text-white/65">
                {val > 0 ? `+${val.toFixed(1)}` : val.toFixed(1)}
              </span>
              <div className="relative flex h-28 w-2.5 items-end justify-center rounded-full bg-white/10">
                <div
                  className="w-full rounded-full transition-all duration-300"
                  style={{
                    height: `${pct}%`,
                    background: "linear-gradient(to top, #865AA4, #D01CFF)",
                  }}
                />
                <div
                  className="absolute h-3.5 w-3.5 rounded-full bg-pulseSoft shadow transition-all duration-300"
                  style={{ bottom: `calc(${pct}% - 7px)` }}
                />
              </div>
              <span className="text-[10px] text-white/50">{band}</span>
            </div>
          );
        })}
      </div>
    </div>
  );
}
