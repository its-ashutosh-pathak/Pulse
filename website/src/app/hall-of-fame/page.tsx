import type { Metadata } from "next";
import Link from "next/link";
import { Award, Crown, Sparkles, Trophy } from "lucide-react";
import { FOUNDING_LISTENERS } from "@/data/foundingListeners";

export const metadata: Metadata = {
  title: "Pulse Hall of Fame — Founding Listeners",
  description: "Celebrating Pulse's Top 25 Founding Listeners.",
  alternates: {
    canonical: "/hall-of-fame",
  },
};

export default function HallOfFamePage() {
  const top3 = FOUNDING_LISTENERS.slice(0, 3);
  const rest = FOUNDING_LISTENERS.slice(3);

  const podiumColors: Record<number, string> = {
    1: "border-amber-400/50 bg-gradient-to-b from-amber-500/20 to-black/60 shadow-[0_0_50px_rgba(251,191,36,0.18)]",
    2: "border-slate-300/40 bg-gradient-to-b from-slate-300/15 to-black/60",
    3: "border-orange-400/40 bg-gradient-to-b from-orange-500/15 to-black/60",
  };

  return (
    <main className="mx-auto max-w-5xl px-6 py-14">
      <div className="mx-auto mb-12 max-w-2xl text-center">
        <div className="mb-4 inline-flex items-center gap-2 rounded-full border border-pulseSoft/35 bg-pulseViolet/20 px-4 py-1.5 text-xs font-bold tracking-wider text-pulseSoft">
          <Trophy className="h-3.5 w-3.5" />
          PULSE HALL OF FAME
        </div>
        <h1 className="mb-3 text-4xl font-extrabold tracking-tight sm:text-5xl">
          Founding <span className="pulse-grad-text">Listeners</span>
        </h1>
        <p className="text-sm leading-relaxed text-white/65 sm:text-base">
          Honoring the Top 25 earliest and most dedicated listeners of Pulse. Every founding
          supporter here will unlock exclusive VIP perks and early features in upcoming releases.
        </p>
      </div>

      {/* Top 3 Podium */}
      <div className="mb-10 grid grid-cols-1 gap-4 md:grid-cols-3">
        {top3.map((listener) => (
          <div
            key={listener.rank}
            className={`relative flex flex-col items-center rounded-3xl border p-6 text-center backdrop-blur-xl ${podiumColors[listener.rank]}`}
          >
            <div className="mb-3 flex h-12 w-12 items-center justify-center rounded-2xl border border-white/15 bg-white/10">
              {listener.rank === 1 ? (
                <Crown className="h-6 w-6 text-amber-300" />
              ) : (
                <Award
                  className={`h-6 w-6 ${
                    listener.rank === 2 ? "text-slate-200" : "text-orange-300"
                  }`}
                />
              )}
            </div>
            <span className="mb-1 text-xs font-extrabold tracking-widest text-pulseSoft">
              RANK #{listener.rank}
            </span>
            <h2 className="mb-2 text-xl font-extrabold text-white">{listener.name}</h2>
            <div className="inline-flex items-center gap-1.5 rounded-full border border-white/10 bg-white/5 px-3 py-1 text-xs font-semibold text-white/80">
              <span>Founding Listener</span>
            </div>
          </div>
        ))}
      </div>

      {/* Ranks #4 - #25 */}
      <div className="glass-card overflow-hidden rounded-3xl">
        <div className="flex items-center justify-between border-b border-white/10 px-6 py-4">
          <div className="flex items-center gap-2 text-sm font-bold text-white">
            <Sparkles className="h-4 w-4 text-pulseSoft" />
            <span>Top 25 Founding Roll</span>
          </div>
          <span className="text-xs text-white/50">Ranks #4 – #25</span>
        </div>

        <div className="divide-y divide-white/5">
          {rest.map((listener) => (
            <div
              key={listener.rank}
              className="flex items-center justify-between gap-4 px-6 py-3.5 transition hover:bg-white/[0.03]"
            >
              <div className="flex items-center gap-4">
                <span className="w-8 text-sm font-extrabold text-pulseSoft">
                  #{listener.rank}
                </span>
                <div>
                  <div className="text-sm font-bold text-white">{listener.name}</div>
                  <div className="text-[11px] text-white/45">Founding Listener</div>
                </div>
              </div>
              <div className="rounded-full border border-white/10 bg-white/5 px-3 py-1 text-xs font-semibold text-white/75">
                Rank #{listener.rank}
              </div>
            </div>
          ))}
        </div>
      </div>

      <div className="mt-10 text-center">
        <Link
          href="/"
          className="inline-flex items-center gap-2 rounded-xl border border-white/15 bg-white/5 px-5 py-2.5 text-xs font-bold text-white transition hover:bg-white/10"
        >
          ← Back to Pulse Home
        </Link>
      </div>
    </main>
  );
}
