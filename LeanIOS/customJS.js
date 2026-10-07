(() => {
  "use strict";

  const blockedHosts = [
    "doubleclick.net",
    "googlesyndication.com",
    "googleadservices.com",
    "adservice.google.com"
  ];

  function isBlocked(url) {
    try {
      const host = new URL(url, location.href).hostname.toLowerCase();

      return blockedHosts.some(
        domain => host === domain || host.endsWith("." + domain)
      );
    } catch {
      return false;
    }
  }

  // Prevent unwanted popup windows.
  const originalOpen = window.open;

  window.open = function(url) {
    if (!url || isBlocked(url)) {
      return null;
    }

    try {
      const target = new URL(url, location.href);

      if (!target.hostname.endsWith("ani.pm")) {
        return null;
      }

      return originalOpen.call(window, target.href, "_self");
    } catch {
      return null;
    }
  };

  // Prevent common popup APIs from being used.
  document.addEventListener(
    "click",
    event => {
      const link = event.target.closest?.("a");

      if (!link) return;

      const href = link.href;

      if (!href) return;

      try {
        const url = new URL(href);

        if (url.protocol !== "https:" &&
            url.protocol !== "http:") {
          event.preventDefault();
          event.stopPropagation();
          return;
        }

        if (!url.hostname.endsWith("ani.pm")) {
          event.preventDefault();
          event.stopPropagation();
        }
      } catch {
        event.preventDefault();
      }
    },
    true
  );

  // Remove common intrusive ad/pop-up elements.
  const observer = new MutationObserver(() => {
    document.querySelectorAll(
      '[class*="popup"],[class*="popunder"],[id*="popup"],[id*="popunder"]'
    ).forEach(el => {
      if (el !== document.body) {
        el.remove();
      }
    });
  });

  observer.observe(document.documentElement, {
    childList: true,
    subtree: true
  });
})();