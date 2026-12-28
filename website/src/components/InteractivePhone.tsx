"use client";

import { useEffect, useRef, useState } from "react";
import { motion } from "framer-motion";
import { Heart, MoreVertical, Music2, Pause, Play, Repeat, Shuffle, SkipBack, SkipForward } from "lucide-react";

const DEMO_LYRICS = [
  "Feeling the rhythm in the dark",
  "Every beat hits right on time",
  "Tap any line to seek instantly",
  "Blended into your album art",
  "3-tier synced lyrics engine",
];

export function InteractivePhone() {
  const [flipped, setFlipped] = useState(false);
  const [isPlaying, setIsPlaying] = useState(true);
  const [activeLine, setActiveLine] = useState(2);
  const wavePathRef = useRef<SVGPathElement | null>(null);
  const phaseRef = useRef(0);
  const ampRef = useRef(2.6);
  const playingRef = useRef(isPlaying);

  useEffect(() => {
    playingRef.current = isPlaying;
  }, [isPlaying]);

  useEffect(() => {
    let raf = 0;
    const renderWave = () => {
      const targetAmp = playingRef.current ? 2.6 : 0;
      ampRef.current += (targetAmp - ampRef.current) * 0.14;
      if (playingRef.current) phaseRef.current += 0.085;

      const startX = 4;
      const thumbX = 152;
      const centerY = 9;
      const wavelength = 24;
      let d = "";
      for (let x = startX; x <= thumbX; x += 2) {
        const y =
          centerY +
          ampRef.current * Math.sin(((x - thumbX) / wavelength) * Math.PI * 2 + phaseRef.current);
        d += x === startX ? `M ${x} ${y.toFixed(2)}` : ` L ${x} ${y.toFixed(2)}`;
      }
      if (wavePathRef.current) {
        wavePathRef.current.setAttribute("d", d);
      }
      raf = requestAnimationFrame(renderWave);
    };
    raf = requestAnimationFrame(renderWave);
    return () => cancelAnimationFrame(raf);
  }, []);

  return (
    <div className="flex flex-col items-center gap-3 select-none">
      <div
        className="relative w-[312px] rounded-[36px] border border-white/15 p-4 pb-5 shadow-[0_30px_90px_rgba(0,0,0,0.85),0_0_70px_rgba(134,90,164,0.22)]"
        style={{
          background:
            "radial-gradient(240px circle at 50% 28%, rgba(134, 90, 164, 0.36), transparent 70%), #0a0a0c",
        }}
      >
        <div className="mb-3.5 flex items-center justify-between text-[10px] font-extrabold tracking-[0.18em] text-pulseSoft">
          <span className="text-white/60">⌄</span>
          <span>PULSE</span>
          <span className="text-white/60">🌙 🎛️</span>
        </div>

        {/* 3D Flip Stage */}
        <div
          onClick={() => setFlipped((f) => !f)}
          className="mb-3.5 aspect-square w-full cursor-pointer"
          style={{ perspective: "1100px" }}
          title="Click to flip between Cover Art and Synced Lyrics"
        >
          <motion.div
            animate={{ rotateY: flipped ? 180 : 0, scale: flipped ? [1, 0.94, 1] : [1, 0.94, 1] }}
            transition={{ duration: 0.55, ease: [0.22, 1, 0.36, 1] }}
            className="relative h-full w-full"
            style={{ transformStyle: "preserve-3d" }}
          >
            {/* Front: Album Art */}
            <div
              className="absolute inset-0 overflow-hidden rounded-2xl border border-white/10"
              style={{ backfaceVisibility: "hidden" }}
            >
              <img
                src="https://raw.githubusercontent.com/its-ashutosh-pathak/Pulse/main/assets/screenshots/1-Home.jpeg"
                alt="Pulse Cover Art"
                className="h-full w-full object-cover"
              />
              <div className="absolute bottom-2.5 left-1/2 flex -translate-x-1/2 items-center gap-1.5 whitespace-nowrap rounded-full border border-white/15 bg-black/70 px-3 py-1 text-[10px] font-medium text-white/85 backdrop-blur-md">
                <Music2 className="h-3 w-3 text-pulseSoft" />
                <span>Tap to flip for lyrics</span>
              </div>
            </div>

            {/* Back: Blended Synced Lyrics */}
            <div
              className="absolute inset-0 flex flex-col justify-center gap-2 rounded-2xl p-3 text-center"
              style={{
                backfaceVisibility: "hidden",
                transform: "rotateY(180deg)",
                background:
                  "radial-gradient(circle at 50% 45%, rgba(134, 90, 164, 0.24), rgba(10, 10, 12, 0.92))",
                WebkitMaskImage:
                  "linear-gradient(to bottom, transparent, #000 18%, #000 82%, transparent)",
                maskImage:
                  "linear-gradient(to bottom, transparent, #000 18%, #000 82%, transparent)",
              }}
            >
              {DEMO_LYRICS.map((line, i) => {
                const isActive = i === activeLine;
                const isNear = Math.abs(i - activeLine) === 1;
                return (
                  <button
                    key={line}
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      setActiveLine(i);
                    }}
                    className={`transition-all duration-200 ${
                      isActive
                        ? "scale-105 text-[13px] font-bold text-pulseSoft"
                        : isNear
                          ? "text-[11.5px] font-semibold text-white/60"
                          : "text-[11.5px] font-semibold text-white/30"
                    }`}
                  >
                    {line}
                  </button>
                );
              })}
            </div>
          </motion.div>
        </div>

        <div className="mb-2.5 flex items-center justify-between">
          <div>
            <div className="text-[15px] font-bold text-pulseSoft">Midnight Pulse</div>
            <div className="text-xs text-white/65">Pulse Audio Engine</div>
          </div>
          <div className="flex items-center gap-2 text-white/75">
            <Heart className="h-4 w-4 text-pulseSoft" />
            <MoreVertical className="h-4 w-4" />
          </div>
        </div>

        {/* Squiggly Seekbar */}
        <svg className="block h-[18px] w-full" viewBox="0 0 276 18">
          <line
            x1="152"
            y1="9"
            x2="272"
            y2="9"
            stroke="rgba(255,255,255,0.22)"
            strokeWidth="3"
            strokeLinecap="round"
          />
          <path
            ref={wavePathRef}
            d="M 4 9 L 152 9"
            fill="none"
            stroke="#c084fc"
            strokeWidth="3"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
          <rect x="149.5" y="2" width="5" height="14" rx="2.5" fill="#c084fc" />
        </svg>

        <div className="mb-2.5 flex justify-between text-[10px] text-white/60">
          <span>1:20</span>
          <span>3:33</span>
        </div>

        <div className="flex items-center justify-evenly">
          <Shuffle className="h-4 w-4 text-pulseSoft" />
          <SkipBack className="h-5 w-5 text-white" />
          <button
            type="button"
            onClick={() => setIsPlaying((p) => !p)}
            aria-label="Toggle playback"
            className="grid h-12 w-12 place-items-center rounded-full bg-white text-oled transition active:scale-95"
          >
            {isPlaying ? <Pause className="h-5 w-5 fill-current" /> : <Play className="h-5 w-5 fill-current" />}
          </button>
          <SkipForward className="h-5 w-5 text-white" />
          <Repeat className="h-4 w-4 text-white/75" />
        </div>
      </div>

      <p className="text-xs text-white/55">
        Interactive demo — tap cover to flip lyrics, tap Play to pause wave
      </p>
    </div>
  );
}
