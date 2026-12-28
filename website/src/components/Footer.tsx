import Link from "next/link";

export function Footer() {
  return (
    <footer className="mt-16 border-t border-white/10 py-10 text-center text-xs text-white/60">
      <div className="mx-auto max-w-6xl px-6">
        <div className="flex flex-wrap items-center justify-center gap-x-5 gap-y-2 text-sm">
          <Link href="/hall-of-fame" className="text-pulseSoft hover:underline">
            Hall of Fame
          </Link>
          <Link href="/about" className="text-pulseSoft hover:underline">
            About
          </Link>
          <Link href="/share" className="text-pulseSoft hover:underline">
            Share Pulse
          </Link>
          <Link href="/privacy-policy" className="text-pulseSoft hover:underline">
            Privacy Policy
          </Link>
          <Link href="/terms" className="text-pulseSoft hover:underline">
            Terms of Use
          </Link>
          <a
            href="https://github.com/its-ashutosh-pathak/Pulse"
            target="_blank"
            rel="noopener noreferrer"
            className="text-pulseSoft hover:underline"
          >
            GitHub
          </a>
        </div>

        <p className="mt-4 text-sm text-white/75">
          Made with ♥ by <strong className="text-white">Ashutosh Pathak</strong>
        </p>

        <p className="mx-auto mt-2 max-w-2xl text-white/50">
          © 2026 Ashutosh Pathak. Pulse is a personal open-source project released under the
          GPL-3.0 license.
        </p>

        <p className="mx-auto mt-2 max-w-2xl text-white/40">
          Pulse is an independent open-source project for educational and personal use, not affiliated
          with or endorsed by any third-party media service.
        </p>
      </div>
    </footer>
  );
}
