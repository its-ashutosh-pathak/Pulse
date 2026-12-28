"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { Download } from "lucide-react";

interface NavbarProps {
  latestTag?: string;
  releaseUrl?: string;
}

const NAV_ITEMS = [
  { label: "Home", href: "/" },
  { label: "Hall of Fame", href: "/hall-of-fame" },
  { label: "About", href: "/about" },
];

export function Navbar({ }: NavbarProps) {
  const pathname = usePathname();

  return (
        <header className="sticky top-3.5 z-50 mx-auto max-w-6xl px-4">
          <nav className="glass-card flex items-center justify-between gap-4 rounded-2xl px-5 py-3">
            {/* Left: Circular ringed logo + Bold brand */}
            <Link
              href="/"
              className="flex items-center gap-3 text-lg font-extrabold tracking-tight text-white"
            >
              <img
                src="/icon.png"
                alt="Pulse"
                className="h-9 w-9 rounded-full object-cover"
              />
              <span>
                <span className="pulse-grad-text">Pulse</span>
              </span>
            </Link>

            {/* Right: Pill-active links + Solid Gradient CTA pill */}
            <div className="flex items-center gap-1 sm:gap-2">
              <div className="hidden items-center gap-1 md:flex">
                {NAV_ITEMS.map((item) => {
                  const isActive =
                    item.href === "/"
                      ? pathname === "/"
                      : !item.href.startsWith("/#") && pathname.startsWith(item.href);

                  return (
                    <Link
                      key={item.href}
                      href={item.href}
                      className={`rounded-full px-4 py-2 text-sm font-semibold transition ${isActive
                          ? "bg-[#1c1a22] text-white"
                          : "text-white/60 hover:text-white"
                        }`}
                    >
                      {item.label}
                    </Link>
                  );
                })}
              </div>

              <Link
                href="/hall-of-fame"
                className={`rounded-full px-3.5 py-2 text-xs font-bold transition md:hidden ${pathname.startsWith("/hall-of-fame")
                    ? "bg-[#1c1a22] text-white"
                    : "text-white/70 hover:text-white"
                  }`}
              >
                Hall of Fame
              </Link>

              <a
                href="https://github.com/its-ashutosh-pathak/Pulse/releases/latest"
                target="_blank"
                rel="noopener noreferrer"
                className="pulse-grad-bg ml-1 inline-flex items-center gap-1.5 rounded-full px-5 py-2 text-sm font-bold text-white shadow-[0_0_24px_rgba(208,28,255,0.35)] transition hover:-translate-y-0.5 hover:brightness-110"
              >
                <span>Download</span>
                <Download className="h-3.5 w-3.5" />
              </a>
            </div>
          </nav>
        </header>
        );
}
