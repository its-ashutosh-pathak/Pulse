"use client";

import { useState } from "react";
import { AnimatePresence, motion } from "framer-motion";
import { ChevronLeft, ChevronRight, Monitor, Smartphone } from "lucide-react";

const MOBILE_SHOTS = [
  { file: "1-Home.jpeg", label: "Home Feed" },
  { file: "2-Player.jpeg", label: "Squiggly Player" },
  { file: "2-Lyrics.jpeg", label: "Blended Synced Lyrics" },
  { file: "3-Player_Queue.jpeg", label: "Up Next Queue" },
  { file: "4-Equalizer.jpeg", label: "10-Band EQ" },
  { file: "4-Sleep_Timer.jpeg", label: "Sleep Timer" },
  { file: "5-Libaray_Playlists.jpeg", label: "Library Playlists" },
  { file: "6-Libaray_Downloads.jpeg", label: "Offline Cache" },
  { file: "7-Libaray_Downloading_Queue.jpeg", label: "Caching Queue" },
  { file: "8-Search.jpeg", label: "Search & Recognition" },
  { file: "9-Settings.jpeg", label: "Settings" },
  { file: "10-Profile.jpeg", label: "Profile & Stats" },
  { file: "11-Profile_Edit_Name.jpeg", label: "Edit Display Name" },
  { file: "12-Prpfile_Edit_Avatar.jpeg", label: "Custom Avatars" },
  { file: "14-Communication.jpeg", label: "Feedback & Support" },
  { file: "14-Communication_Announcements.jpeg", label: "In-App Announcements" },
];

const DESKTOP_SHOTS = [
  { file: "15.png", label: "Desktop Home & Library" },
  { file: "16.png", label: "Desktop Playlists" },
  { file: "17.png", label: "Desktop Offline Cache" },
  { file: "18.png", label: "Desktop Search" },
  { file: "19.png", label: "Desktop Now Playing" },
  { file: "20.png", label: "Desktop Settings" },
  { file: "21.png", label: "Desktop Profile" },
];

export function ScreenshotShowcase() {
  const [tab, setTab] = useState<"mobile" | "desktop">("mobile");
  const [index, setIndex] = useState(1);
  const [direction, setDirection] = useState(1);

  const shots = tab === "mobile" ? MOBILE_SHOTS : DESKTOP_SHOTS;
  const safeIndex = index % shots.length;

  const go = (nextIdx: number, dir: number) => {
    setDirection(dir);
    setIndex((nextIdx + shots.length) % shots.length);
  };

  const switchTab = (nextTab: "mobile" | "desktop") => {
    setTab(nextTab);
    setIndex(nextTab === "mobile" ? 1 : 0);
    setDirection(1);
  };

  const getRelativeOffset = (i: number) => {
    const len = shots.length;
    let diff = i - safeIndex;
    if (diff > len / 2) diff -= len;
    if (diff < -len / 2) diff += len;
    return diff;
  };

  return (
    <div>
      {/* Platform Tabs */}
      <div className="mb-8 flex justify-center">
        <div className="glass-card inline-flex rounded-full p-1">
          <button
            type="button"
            onClick={() => switchTab("mobile")}
            className={`inline-flex items-center gap-2 rounded-full px-5 py-2 text-xs font-bold transition ${
              tab === "mobile"
                ? "pulse-grad-bg text-white shadow"
                : "text-white/65 hover:text-white"
            }`}
          >
            <Smartphone className="h-3.5 w-3.5" />
            Android Mobile
          </button>
          <button
            type="button"
            onClick={() => switchTab("desktop")}
            className={`inline-flex items-center gap-2 rounded-full px-5 py-2 text-xs font-bold transition ${
              tab === "desktop"
                ? "pulse-grad-bg text-white shadow"
                : "text-white/65 hover:text-white"
            }`}
          >
            <Monitor className="h-3.5 w-3.5" />
            Windows Desktop
          </button>
        </div>
      </div>

      {tab === "mobile" ? (
        /* Mobile 3-card spotlight carousel with sliding animation */
        <div className="relative mx-auto max-w-5xl overflow-hidden py-4">
          <button
            type="button"
            aria-label="Previous screenshot"
            onClick={() => go(safeIndex - 1, -1)}
            className="glass-card absolute left-2 top-1/2 z-30 grid h-11 w-11 -translate-y-1/2 place-items-center rounded-full text-white/80 transition hover:scale-105 hover:border-pulseSoft/60 hover:text-white sm:left-4"
          >
            <ChevronLeft className="h-5 w-5" />
          </button>

          <button
            type="button"
            aria-label="Next screenshot"
            onClick={() => go(safeIndex + 1, 1)}
            className="glass-card absolute right-2 top-1/2 z-30 grid h-11 w-11 -translate-y-1/2 place-items-center rounded-full text-white/80 transition hover:scale-105 hover:border-pulseSoft/60 hover:text-white sm:right-4"
          >
            <ChevronRight className="h-5 w-5" />
          </button>

          <div className="relative flex h-[470px] items-center justify-center sm:h-[520px]">
            {shots.map((shot, i) => {
              const offset = getRelativeOffset(i);
              const isVisible = Math.abs(offset) <= 2;
              if (!isVisible) return null;

              const isCenter = offset === 0;
              const xOffset = offset * 240;
              const scale = isCenter ? 1 : Math.abs(offset) === 1 ? 0.84 : 0.7;
              const opacity = isCenter ? 1 : Math.abs(offset) === 1 ? 0.55 : 0.2;
              const zIndex = isCenter ? 20 : Math.abs(offset) === 1 ? 10 : 5;

              return (
                <motion.button
                  key={shot.file}
                  type="button"
                  onClick={() => {
                    if (offset !== 0) go(i, offset > 0 ? 1 : -1);
                  }}
                  initial={false}
                  animate={{
                    x: xOffset,
                    scale,
                    opacity,
                    zIndex,
                  }}
                  transition={{
                    type: "spring",
                    stiffness: 260,
                    damping: 26,
                  }}
                  className={`absolute flex flex-col items-center focus:outline-none ${
                    isCenter ? "cursor-default" : "cursor-pointer"
                  }`}
                >
                  <div
                    className={`w-[210px] overflow-hidden rounded-[34px] border-[3px] bg-[#0b0910] p-1.5 transition sm:w-[230px] sm:rounded-[38px] sm:p-2 ${
                      isCenter
                        ? "border-white/25 shadow-[0_28px_80px_rgba(0,0,0,0.9),0_0_45px_rgba(208,28,255,0.2)]"
                        : "border-white/10 shadow-[0_20px_50px_rgba(0,0,0,0.7)]"
                    }`}
                  >
                    <div className="overflow-hidden rounded-[26px] bg-black sm:rounded-[30px]">
                      <img
                        src={`/screenshots/${shot.file}`}
                        alt={`Pulse Music — ${shot.label}`}
                        className="block h-auto w-full object-cover"
                      />
                    </div>
                  </div>
                </motion.button>
              );
            })}
          </div>

          {/* Active caption + pagination dots */}
          <div className="mt-2 text-center">
            <div className="mb-3 text-sm font-bold text-white/85">
              {shots[safeIndex]?.label}
            </div>
            <div className="flex items-center justify-center gap-2">
              {shots.map((shot, i) => {
                const active = i === safeIndex;
                return (
                  <button
                    key={shot.file}
                    type="button"
                    aria-label={`View ${shot.label}`}
                    onClick={() => go(i, i > safeIndex ? 1 : -1)}
                    className={`h-2 rounded-full transition-all ${
                      active
                        ? "pulse-grad-bg w-7"
                        : "w-2 bg-white/20 hover:bg-white/40"
                    }`}
                  />
                );
              })}
            </div>
          </div>
        </div>
      ) : (
        /* Desktop sliding carousel */
        <div className="relative mx-auto max-w-4xl">
          <button
            type="button"
            aria-label="Previous desktop screenshot"
            onClick={() => go(safeIndex - 1, -1)}
            className="glass-card absolute left-2 top-1/2 z-30 grid h-11 w-11 -translate-y-1/2 place-items-center rounded-full text-white/80 transition hover:scale-105 hover:border-pulseSoft/60 hover:text-white sm:-left-5"
          >
            <ChevronLeft className="h-5 w-5" />
          </button>

          <button
            type="button"
            aria-label="Next desktop screenshot"
            onClick={() => go(safeIndex + 1, 1)}
            className="glass-card absolute right-2 top-1/2 z-30 grid h-11 w-11 -translate-y-1/2 place-items-center rounded-full text-white/80 transition hover:scale-105 hover:border-pulseSoft/60 hover:text-white sm:-right-5"
          >
            <ChevronRight className="h-5 w-5" />
          </button>

          <div className="glass-card overflow-hidden rounded-3xl p-3">
            <div className="relative overflow-hidden rounded-2xl bg-black">
              <AnimatePresence mode="wait" custom={direction}>
                <motion.img
                  key={shots[safeIndex].file}
                  src={`/screenshots/${shots[safeIndex].file}`}
                  alt={`Pulse Music — ${shots[safeIndex].label}`}
                  custom={direction}
                  initial={{ opacity: 0, x: direction * 60 }}
                  animate={{ opacity: 1, x: 0 }}
                  exit={{ opacity: 0, x: direction * -60 }}
                  transition={{ duration: 0.28, ease: "easeOut" }}
                  className="block h-auto w-full object-cover"
                />
              </AnimatePresence>
            </div>
          </div>

          <div className="mt-4 text-center">
            <div className="mb-3 text-sm font-bold text-white/85">
              {shots[safeIndex]?.label}
            </div>
            <div className="flex items-center justify-center gap-2">
              {shots.map((shot, i) => {
                const active = i === safeIndex;
                return (
                  <button
                    key={shot.file}
                    type="button"
                    aria-label={`View ${shot.label}`}
                    onClick={() => go(i, i > safeIndex ? 1 : -1)}
                    className={`h-2 rounded-full transition-all ${
                      active
                        ? "pulse-grad-bg w-7"
                        : "w-2 bg-white/20 hover:bg-white/40"
                    }`}
                  />
                );
              })}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
