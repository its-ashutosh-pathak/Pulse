"use client";

import { motion } from "framer-motion";

export function HeroPhoneFan() {
  return (
    <div className="relative mx-auto flex h-[430px] w-full max-w-[520px] items-center justify-center sm:h-[500px]">
      {/* Ambient Pulse glow behind the 3 phones */}
      <div className="pointer-events-none absolute inset-0 flex items-center justify-center">
        <div className="h-72 w-72 rounded-full bg-pulseOrchid/25 blur-[95px]" />
        <div className="absolute h-56 w-56 translate-x-10 rounded-full bg-pulseViolet/30 blur-[85px]" />
      </div>

      {/* Left Phone — Home Feed (tilted left) */}
      <motion.div
        initial={{ opacity: 0, x: -30, rotate: -14 }}
        animate={{ opacity: 1, x: 0, rotate: -11 }}
        transition={{ duration: 0.6, ease: "easeOut" }}
        whileHover={{ y: -8, rotate: -8, transition: { duration: 0.25 } }}
        className="relative z-10 -mr-14 mt-6 w-[155px] overflow-hidden rounded-[28px] border-[3px] border-white/15 bg-[#09080c] p-1.5 shadow-[0_24px_60px_rgba(0,0,0,0.85)] sm:-mr-16 sm:w-[190px] sm:rounded-[34px] sm:p-2"
      >
        <div className="overflow-hidden rounded-[22px] bg-black sm:rounded-[26px]">
          <img
            src="/screenshots/1-Home.jpeg"
            alt="Pulse Music open-source Android player home screen"
            className="block h-auto w-full object-cover"
          />
        </div>
      </motion.div>

      {/* Center Phone — Player (upright, front & largest) */}
      <motion.div
        initial={{ opacity: 0, y: 24, scale: 0.96 }}
        animate={{ opacity: 1, y: 0, scale: 1 }}
        transition={{ duration: 0.6, delay: 0.08, ease: "easeOut" }}
        whileHover={{ y: -10, scale: 1.02, transition: { duration: 0.25 } }}
        className="relative z-30 w-[180px] overflow-hidden rounded-[32px] border-[3px] border-white/25 bg-[#0d0a12] p-1.5 shadow-[0_30px_90px_rgba(0,0,0,0.95),0_0_50px_rgba(208,28,255,0.22)] sm:w-[225px] sm:rounded-[38px] sm:p-2"
      >
        <div className="overflow-hidden rounded-[26px] bg-black sm:rounded-[30px]">
          <img
            src="/screenshots/2-Player.jpeg"
            alt="Pulse Music now playing screen with squiggly seekbar"
            className="block h-auto w-full object-cover"
          />
        </div>
      </motion.div>

      {/* Right Phone — Search & Explore (tilted right) */}
      <motion.div
        initial={{ opacity: 0, x: 30, rotate: 14 }}
        animate={{ opacity: 1, x: 0, rotate: 11 }}
        transition={{ duration: 0.6, delay: 0.14, ease: "easeOut" }}
        whileHover={{ y: -8, rotate: 8, transition: { duration: 0.25 } }}
        className="relative z-20 -ml-14 mt-6 w-[155px] overflow-hidden rounded-[28px] border-[3px] border-white/15 bg-[#09080c] p-1.5 shadow-[0_24px_60px_rgba(0,0,0,0.85)] sm:-ml-16 sm:w-[190px] sm:rounded-[34px] sm:p-2"
      >
        <div className="overflow-hidden rounded-[22px] bg-black sm:rounded-[26px]">
          <img
            src="/screenshots/8-Search.jpeg"
            alt="Pulse Music search and Rust audio recognition screen"
            className="block h-auto w-full object-cover"
          />
        </div>
      </motion.div>
    </div>
  );
}
