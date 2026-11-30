export interface DocLink {
  href: string;
  label: string;
}

export interface DocGroup {
  title: string;
  links: DocLink[];
}

export const DOCS_NAV: DocGroup[] = [
  {
    title: "Getting started",
    links: [
      { href: "/docs/", label: "Overview" },
      { href: "/docs/installation/", label: "Installation" },
      { href: "/docs/channels/", label: "Stable and Pre-Release" },
      { href: "/docs/sideloading/", label: "Sideloading" },
      { href: "/docs/faq/", label: "FAQ" },
    ],
  },
  {
    title: "The app",
    links: [
      { href: "/features/", label: "Features" },
      { href: "/platforms/", label: "Platforms" },
      { href: "/releases/", label: "Releases" },
      { href: "/changelog/", label: "Changelog" },
    ],
  },
  {
    title: "Project",
    links: [
      { href: "/privacy/", label: "Privacy" },
      { href: "/about/", label: "About" },
      { href: "/download/", label: "Download" },
    ],
  },
];
