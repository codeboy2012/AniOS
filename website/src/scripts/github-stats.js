/**
 * Progressive enhancement for the GitHub statistics dashboard and the compact
 * homepage band. The checked-in public/stats.json is the only data source the
 * browser reads; GitHub tokens never reach this code.
 */

const CACHE_KEY = "ani-github-stats-v1";
const number = new Intl.NumberFormat("en-US");
const dayFormat = new Intl.DateTimeFormat("en", {
  day: "numeric",
  month: "short",
  year: "numeric",
  timeZone: "UTC",
});
const stampFormat = new Intl.DateTimeFormat("en", {
  day: "numeric",
  month: "short",
  year: "numeric",
  hour: "numeric",
  minute: "2-digit",
  timeZone: "UTC",
  timeZoneName: "short",
});

const escapeHTML = (value) =>
  String(value ?? "").replace(/[&<>"']/g, (character) => {
    switch (character) {
      case "&":
        return "&amp;";
      case "<":
        return "&lt;";
      case ">":
        return "&gt;";
      case '"':
        return "&quot;";
      case "'":
        return "&#39;";
      default:
        return character;
    }
  });

const githubURL = (value, fallback = "https://github.com/codeboy2012/AniOS") => {
  try {
    const parsed = new URL(value);
    if (parsed.protocol === "https:" && parsed.hostname === "github.com") return parsed.href;
  } catch {}
  return fallback;
};

const formatNumber = (value) => {
  if (value === null || value === undefined || value === "") return "Unavailable";
  return Number.isFinite(Number(value)) ? number.format(Number(value)) : "Unavailable";
};

const formatDate = (value, formatter = dayFormat) => {
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? "Unavailable" : formatter.format(parsed);
};

const relativeTime = (value) => {
  const time = new Date(value).getTime();
  if (!Number.isFinite(time)) return "unknown";
  const minutes = Math.max(0, Math.round((Date.now() - time) / 60_000));
  if (minutes < 1) return "just now";
  if (minutes < 60) return `${minutes} min ago`;
  const hours = Math.round(minutes / 60);
  if (hours < 24) return `${hours} hr ago`;
  const days = Math.round(hours / 24);
  return `${days} day${days === 1 ? "" : "s"} ago`;
};

const plural = (count, singular, pluralForm = `${singular}s`) =>
  `${formatNumber(count)} ${Number(count) === 1 ? singular : pluralForm}`;

const formatSize = (sizeKb) => {
  if (!Number.isFinite(Number(sizeKb)) || Number(sizeKb) < 0) return "Unavailable";
  if (Number(sizeKb) < 1024) return `${formatNumber(sizeKb)} KiB`;
  return `${(Number(sizeKb) / 1024).toFixed(1)} MiB`;
};

const isStale = (data) => {
  const generated = new Date(data.generatedAt).getTime();
  if (!Number.isFinite(generated)) return false;
  const ttl = Number(data.cache?.ttlMinutes) || 30;
  return Date.now() - generated > ttl * 2 * 60_000;
};

const updatedLabel = (data) =>
  `Updated <time datetime="${escapeHTML(data.generatedAt)}">${escapeHTML(
    formatDate(data.generatedAt, stampFormat),
  )}</time> · ${escapeHTML(relativeTime(data.generatedAt))}`;

const sourceURL = (data) => githubURL(data.source?.url);

const visibilityLabel = (data) =>
  data.repository?.private || data.source?.visibility === "private" ? "Private repository" : "Public repository";

const partialNote = (data) => {
  const labels = {
    issuesComplete: "issues",
    pullRequestsComplete: "pull requests",
    contributorsComplete: "contributors",
    commitsComplete: "commit history",
    releasesComplete: "releases",
  };
  const missing = Object.entries(labels)
    .filter(([key]) => data.quality?.[key] === false)
    .map(([, label]) => label);
  if (missing.length === 0) return "";
  return `<div class="gh-note gh-note--warn"><strong>Partial data.</strong> GitHub returned truncated ${missing.join(
    ", ",
  )} collections, so those totals may be lower bounds.</div>`;
};

const staleNote = (data) =>
  isStale(data)
    ? `<div class="gh-note gh-note--warn"><strong>Stale snapshot.</strong> The latest scheduled refresh did not replace this cache; the last successful values are shown with their original timestamp.</div>`
    : "";

const offlineNote = () =>
  `<div class="gh-note gh-note--warn"><strong>Browser cache.</strong> The live snapshot could not be refreshed, so the last copy saved in this browser is shown. No fallback numbers were generated.</div>`;

const metric = (label, value, note) => `
  <div class="gh-metric">
    <span class="gh-metric__label">${escapeHTML(label)}</span>
    <strong class="gh-metric__value${Number(value) === 0 ? " is-zero" : ""}">${escapeHTML(value)}</strong>
    <span class="gh-metric__note">${escapeHTML(note)}</span>
  </div>`;

const compactMetric = (label, value, note) => `
  <div class="gh-compact-metric">
    <dt>${escapeHTML(label)}</dt>
    <dd>${escapeHTML(value)}</dd>
    <span>${escapeHTML(note)}</span>
  </div>`;

const barRows = (rows) => {
  const known = (value) => value !== null && value !== undefined && Number.isFinite(Number(value));
  const max = Math.max(0, ...rows.map((row) => (known(row.value) ? Number(row.value) : 0)));
  return `<div class="gh-bars" role="list">
    ${rows
      .map((row) => {
        const value = known(row.value) ? Number(row.value) : null;
        const width = value !== null && max > 0 ? Math.max(value > 0 ? 2 : 0, (value / max) * 100) : 0;
        return `<div class="gh-bar-row" role="listitem">
          <span class="gh-bar-row__label">${escapeHTML(row.label)}</span>
          <span class="gh-bar-track" aria-hidden="true"><span class="gh-bar-fill" style="width:${width}%"></span></span>
          <span class="gh-bar-row__value">${escapeHTML(value === null ? "Unavailable" : formatNumber(value))}</span>
        </div>`;
      })
      .join("")}
  </div>
  <p class="gh-chart-caption">Each bar is labelled with its exact GitHub counter.</p>`;
};

const dataTable = (headers, rows, caption) => `
  <details class="gh-details">
    <summary>View data table</summary>
    <div class="gh-table-wrap">
      <table class="gh-table">
        <caption>${escapeHTML(caption)}</caption>
        <thead><tr>${headers.map((header) => `<th scope="col">${escapeHTML(header)}</th>`).join("")}</tr></thead>
        <tbody>${rows
          .map(
            (row) =>
              `<tr>${row.map((cell) => `<td>${escapeHTML(cell)}</td>`).join("")}</tr>`,
          )
          .join("")}</tbody>
      </table>
    </div>
  </details>`;

const compactMarkup = (data, { offline = false, pageURL = "./stats/" } = {}) => {
  const privateLabel = visibilityLabel(data);
  const updated = updatedLabel(data);
  return `
    <dl class="gh-compact-grid">
      ${compactMetric("Stars", formatNumber(data.repository.stars), "Stargazers")}
      ${compactMetric("Forks", formatNumber(data.repository.forks), "Repository forks")}
      ${compactMetric("Contributors", formatNumber(data.contributors.total), "GitHub contributors")}
      ${compactMetric("Downloads", formatNumber(data.downloads.total), "GitHub release assets")}
      ${compactMetric("Open PRs", formatNumber(data.pullRequests.open), "Pull requests open")}
    </dl>
    <div class="gh-compact-foot">
      <span class="gh-compact-status"><span class="dot"></span>${escapeHTML(privateLabel)} · ${updated}</span>
      <span class="gh-compact-note">Download counts are cumulative asset download events, not unique users or installs.</span>
      <a class="gh-link" href="${escapeHTML(pageURL || "./stats/")}">Full statistics dashboard →</a>
    </div>
    ${offline ? offlineNote() : ""}
    ${staleNote(data)}
  `;
};

const issueList = (issues) => {
  if (!issues?.length) {
    return `<p class="gh-empty">No issues have been opened in this repository.</p>`;
  }
  return `<ul class="gh-activity-list">
    ${issues
      .map(
        (issue) => `<li>
          <a href="${escapeHTML(githubURL(issue.url))}">#${escapeHTML(issue.number)} ${escapeHTML(issue.title)}</a>
          <span>${escapeHTML(issue.state)} · opened ${escapeHTML(formatDate(issue.createdAt))}${
            issue.closedAt ? ` · closed ${escapeHTML(formatDate(issue.closedAt))}` : ""
          }</span>
        </li>`,
      )
      .join("")}
  </ul>`;
};

const pullList = (pulls, mergedOnly = false) => {
  const items = (pulls ?? []).filter((pull) => !mergedOnly || pull.merged);
  if (items.length === 0) {
    return `<p class="gh-empty">${
      mergedOnly
        ? "No pull requests have been merged in this repository."
        : "No pull requests have been opened in this repository."
    }</p>`;
  }
  return `<ul class="gh-activity-list">
    ${items
      .map(
        (pull) => `<li>
          <a href="${escapeHTML(githubURL(pull.url))}">#${escapeHTML(pull.number)} ${escapeHTML(pull.title)}</a>
          <span>${pull.merged ? "merged" : escapeHTML(pull.state)} · opened ${escapeHTML(
            formatDate(pull.createdAt),
          )}${pull.mergedAt ? ` · merged ${escapeHTML(formatDate(pull.mergedAt))}` : ""}</span>
        </li>`,
      )
      .join("")}
  </ul>`;
};

const commitList = (commits) => {
  if (!commits?.length) return `<p class="gh-empty">No commits were returned for the default branch.</p>`;
  return `<ol class="gh-commit-list">
    ${commits
      .map(
        (commit) => `<li>
          <a class="gh-commit-message" href="${escapeHTML(githubURL(commit.url))}">${escapeHTML(
            commit.message || "Commit",
          )}</a>
          <span class="gh-commit-meta"><span class="mono">${escapeHTML(
            commit.shortSha || commit.sha?.slice(0, 7) || "unknown",
          )}</span> · ${escapeHTML(commit.author?.login || commit.author?.name || "unknown author")} · ${escapeHTML(
            formatDate(commit.date),
          )}</span>
        </li>`,
      )
      .join("")}
  </ol>`;
};

const contributorList = (contributors) => {
  if (!contributors?.recent?.length) {
    return `<p class="gh-empty">No commit authors were returned for the last 90 days.</p>`;
  }
  return `<ul class="gh-contributor-list">
    ${contributors.recent
      .map((person) => {
        const initials = String(person.login || "?").slice(0, 2).toUpperCase();
        return `<li>
          <span class="gh-avatar" aria-hidden="true">${escapeHTML(initials)}</span>
          <span class="gh-contributor-name">${escapeHTML(person.login)}<small>${escapeHTML(
            `${plural(person.commitsLast90Days, "commit")} in 90 days`,
          )}${person.contributions !== null ? ` · ${escapeHTML(plural(person.contributions, "contribution"))} total` : ""}</small></span>
          <span class="gh-contributor-count">${escapeHTML(formatNumber(person.commitsLast90Days))}</span>
        </li>`;
      })
      .join("")}
  </ul>`;
};

const dashboardMarkup = (data, { offline = false } = {}) => {
  const repository = data.repository;
  const releases = data.releases;
  const downloads = data.downloads;
  const commits = data.commits;
  const issues = data.issues;
  const pulls = data.pullRequests;
  const assets = (releases.items ?? []).flatMap((release) =>
    (release.assets ?? []).map((asset) => ({ ...asset, tag: release.tag, channel: release.channel })),
  );
  const assetRows = assets.map((asset) => ({
    label: asset.name,
    value: Number.isFinite(asset.downloads) ? asset.downloads : null,
  }));
  const latest = commits.latest;
  const latestURL = githubURL(latest?.url);
  const mergedContributions = (pulls.recent ?? []).filter((pull) => pull.merged);
  const health = [];
  const openWork = Number(issues.open) + Number(pulls.open);
  health.push(
    openWork === 0
      ? "No open issues or pull requests."
      : `${plural(issues.open, "open issue")} and ${plural(pulls.open, "open pull request")}.`,
  );
  health.push(
    releases.published === 1
      ? "One published GitHub release."
      : `${plural(releases.published, "published GitHub release")}.`,
  );
  health.push(
    commits.last90Days > 0
      ? `${plural(commits.last90Days, "commit")} from ${
          commits.complete === false ? "at least " : ""
        }${plural(data.contributors.total, "contributor")} in the last 90 days.`
      : "No commits in the last 90 days.",
  );
  if (repository.private) {
    health.push(
      "This repository is private, so stars, forks and watchers currently read 0; they are not a measure of app usage.",
    );
  }
  const aniosValue = downloads.aniosAvailable ? formatNumber(downloads.aniosTotal) : "Unavailable";
  const aniosNote = downloads.aniosAvailable
    ? "GitHub release assets"
    : "No AniOS 2.x GitHub release assets";
  const weekRows = commits.weeks ?? [];
  const maxWeek = Math.max(1, ...weekRows.map((week) => week.count));
  const weekTable = dataTable(
    ["Week starting", "Commits"],
    weekRows.map((week) => [week.start, String(week.count)]),
    "Commits per UTC week",
  );
  const assetTable = dataTable(
    ["Asset", "Release", "Downloads"],
    assets.map((asset) => [asset.name, asset.tag, formatNumber(asset.downloads)]),
    "GitHub release asset downloads",
  );
  const releaseRows = (releases.items ?? []).map((release) => [
    release.tag,
    release.channel,
    formatDate(release.publishedAt),
    String(release.assets?.length ?? 0),
    formatNumber(release.totalDownloads),
  ]);

  return `
    <div class="gh-toolbar">
      <div class="gh-toolbar__status">
        <span class="gh-badge"><span class="dot"></span>${escapeHTML(visibilityLabel(data))}</span>
        <span class="gh-updated" aria-live="polite">${updatedLabel(data)}</span>
        ${isStale(data) ? `<span class="gh-badge gh-badge--warn">Stale cache</span>` : ""}
      </div>
      <a class="gh-link" href="${escapeHTML(sourceURL(data))}" rel="noopener">View repository ↗</a>
    </div>
    ${offline ? offlineNote() : ""}
    ${staleNote(data)}
    ${partialNote(data)}

    <section class="gh-section" aria-labelledby="gh-overview">
      <div class="gh-section-head">
        <div><p class="gh-kicker">01 / Overview</p><h2 id="gh-overview">Repository at a glance</h2></div>
        <p class="gh-section-copy">Current totals from the GitHub repository. Nothing is inferred from website traffic or app installs.</p>
      </div>
      <div class="gh-metrics">
        ${metric("Stars", formatNumber(repository.stars), "Stargazers")}
        ${metric("Forks", formatNumber(repository.forks), "Repository forks")}
        ${metric("Watchers", formatNumber(repository.watchers), "Subscribers, not active users")}
        ${metric("Contributors", formatNumber(data.contributors.total), "GitHub contributors")}
        ${metric("Open issues", formatNumber(issues.open), "Genuine issues, PRs excluded")}
        ${metric("Open PRs", formatNumber(pulls.open), "Pull requests open")}
        ${metric("Commits · 90d", formatNumber(commits.last90Days), "Default branch")}
        ${metric("Releases", formatNumber(releases.published), "Published, drafts excluded")}
      </div>
      <div class="gh-facts">
        <div><span>Default branch</span><strong class="mono">${escapeHTML(repository.defaultBranch)}</strong></div>
        <div><span>Repository size</span><strong>${escapeHTML(formatSize(repository.sizeKb))}</strong></div>
        <div><span>Created</span><strong>${escapeHTML(formatDate(repository.createdAt))}</strong></div>
        <div class="gh-fact--wide">
          <span>Latest commit</span>
          <strong><a href="${escapeHTML(latestURL)}">${escapeHTML(latest?.shortSha || "Unavailable")}</a> <span class="gh-fact__date">${escapeHTML(
            formatDate(latest?.date),
          )}</span></strong>
          <p>${escapeHTML(latest?.message || "No commit was returned.")}</p>
        </div>
      </div>
    </section>

    <section class="gh-section" aria-labelledby="gh-downloads">
      <div class="gh-section-head">
        <div><p class="gh-kicker">02 / Releases &amp; downloads</p><h2 id="gh-downloads">Release assets, counted by GitHub.</h2></div>
        <p class="gh-section-copy">GitHub’s <code>download_count</code> is a cumulative asset event counter. It is not a unique-user count, an install count, or a measure of app usage.</p>
      </div>
      <div class="gh-split">
        <div class="gh-total-card">
          <span class="gh-kicker">Total GitHub release downloads</span>
          <strong class="gh-total">${escapeHTML(formatNumber(downloads.total))}</strong>
          <p class="small">Across ${escapeHTML(plural(releases.published, "published release"))} and ${escapeHTML(
            plural(assets.length, "asset"),
          )}.</p>
          <dl class="gh-mini-grid">
            <div><dt>Stable channel</dt><dd>${escapeHTML(formatNumber(downloads.stable))}</dd></div>
            <div><dt>Pre-release</dt><dd>${escapeHTML(formatNumber(downloads.prerelease))}</dd></div>
            <div><dt>AniOS 2.x</dt><dd>${escapeHTML(aniosValue)}</dd></div>
            <div><dt>Legacy v1.2</dt><dd>${escapeHTML(formatNumber(downloads.legacyTotal))}</dd></div>
          </dl>
          <p class="gh-tiny">${escapeHTML(aniosNote)}. Website-hosted files are not counted here.</p>
        </div>
        <figure class="gh-chart-card">
          <figcaption><h3>Downloads by asset</h3><span>${escapeHTML(
            assets.length ? "Exact GitHub counters" : "No assets returned",
          )}</span></figcaption>
          ${barRows(assetRows)}
          ${assetTable}
        </figure>
      </div>
      <div class="gh-platform-grid">
        <div class="gh-platform"><span>iOS</span><strong>${escapeHTML(formatNumber(downloads.byPlatform.ios))}</strong><small>Legacy IPA${downloads.aniosAvailable ? " + AniOS" : "; no 2.x asset"}</small></div>
        <div class="gh-platform"><span>macOS</span><strong>${escapeHTML(formatNumber(downloads.byPlatform.macos))}</strong><small>No GitHub DMG</small></div>
        <div class="gh-platform"><span>Android</span><strong>${escapeHTML(formatNumber(downloads.byPlatform.android))}</strong><small>Legacy APK</small></div>
        <div class="gh-platform"><span>tvOS</span><strong>${escapeHTML(formatNumber(downloads.byPlatform.tvos))}</strong><small>Legacy archive</small></div>
      </div>
      <div class="gh-release-facts">
        <div><span>Latest stable</span><strong>${escapeHTML(releases.latestStable?.tag || "None")}</strong><small>${
          releases.latestStable ? escapeHTML(formatDate(releases.latestStable.publishedAt)) : "No stable release"
        }</small></div>
        <div><span>Latest beta</span><strong>${escapeHTML(releases.latestPrerelease?.tag || "None")}</strong><small>${
          releases.latestPrerelease ? escapeHTML(formatDate(releases.latestPrerelease.publishedAt)) : "No pre-release"
        }</small></div>
        <div><span>Release interval</span><strong>${releases.averageDaysBetween === null ? "Unavailable" : `${escapeHTML(releases.averageDaysBetween)} days`}</strong><small>${escapeHTML(
          releases.frequencyNote,
        )}</small></div>
      </div>
      <div class="gh-note">AniOS 2.x is distributed from this website, not from GitHub Releases. Its files have no reliable GitHub download counter and are deliberately not merged into this total. ${escapeHTML(
        downloads.note,
      )}</div>
    </section>

    <section class="gh-section" aria-labelledby="gh-activity">
      <div class="gh-section-head">
        <div><p class="gh-kicker">03 / Development activity</p><h2 id="gh-activity">Commits, week by week.</h2></div>
        <p class="gh-section-copy">The last 90 days on the default branch. Weekly bars use complete UTC weeks; the table exposes the exact underlying counts.</p>
      </div>
      <div class="gh-activity-stats">
        <div><span>Last 7 days</span><strong>${escapeHTML(formatNumber(commits.last7Days))}</strong><small>commits</small></div>
        <div><span>Last 30 days</span><strong>${escapeHTML(formatNumber(commits.last30Days))}</strong><small>commits</small></div>
        <div><span>Last 90 days</span><strong>${escapeHTML(formatNumber(commits.last90Days))}</strong><small>commits</small></div>
      </div>
      <div class="gh-split">
        <figure class="gh-chart-card gh-chart-card--columns">
          <figcaption><h3>Commits by week</h3><span>12 UTC weeks · default branch</span></figcaption>
          <div class="gh-columns" role="img" aria-label="${escapeHTML(
            weekRows.map((week) => `${week.label}: ${week.count}`).join(", "),
          )}">
            ${weekRows
              .map(
                (week) => `<div class="gh-column">
                  <span class="gh-column__count">${escapeHTML(String(week.count))}</span>
                  <span class="gh-column__track" aria-hidden="true"><span class="gh-column__fill" style="height:${Math.max(
                    week.count > 0 ? 8 : 0,
                    (week.count / maxWeek) * 100,
                  )}%"></span></span>
                  <span class="gh-column__label">${escapeHTML(week.label)}</span>
                </div>`,
              )
              .join("")}
          </div>
          ${weekTable}
        </figure>
        <div class="gh-card">
          <h3>Latest commits</h3>
          ${commitList(commits.recent)}
        </div>
      </div>
      <div class="gh-two-col">
        <div class="gh-card">
          <h3>Contributors with recent activity</h3>
          <p class="gh-card__note">Aggregated from commit authors in the last 90 days; no generated identities.</p>
          ${contributorList(data.contributors)}
        </div>
        <div class="gh-card gh-health">
          <h3>Repository health</h3>
          <ul>${health.map((item) => `<li>${escapeHTML(item)}</li>`).join("")}</ul>
          <p class="gh-card__note">A summary of current counts, not a score. Historical trends are omitted where the repository does not have enough data to make them meaningful.</p>
        </div>
      </div>
    </section>

    <section class="gh-section" aria-labelledby="gh-community">
      <div class="gh-section-head">
        <div><p class="gh-kicker">04 / Community</p><h2 id="gh-community">Issues and pull requests.</h2></div>
        <p class="gh-section-copy">Issues are counted separately from pull requests. GitHub’s issues endpoint returns both, so the dashboard filters PRs out before counting.</p>
      </div>
      <div class="gh-status-grid">
        <article class="gh-status-card">
          <div><span class="gh-kicker">Issues</span><strong>${escapeHTML(formatNumber(issues.open))}<small> open</small></strong></div>
          <dl><div><dt>Closed</dt><dd>${escapeHTML(formatNumber(issues.closed))}</dd></div><div><dt>Total</dt><dd>${escapeHTML(formatNumber(issues.total))}</dd></div></dl>
        </article>
        <article class="gh-status-card">
          <div><span class="gh-kicker">Pull requests</span><strong>${escapeHTML(formatNumber(pulls.open))}<small> open</small></strong></div>
          <dl><div><dt>Merged</dt><dd>${escapeHTML(formatNumber(pulls.merged))}</dd></div><div><dt>Closed unmerged</dt><dd>${escapeHTML(formatNumber(pulls.closedUnmerged))}</dd></div><div><dt>Total</dt><dd>${escapeHTML(formatNumber(pulls.total))}</dd></div></dl>
        </article>
      </div>
      <div class="gh-two-col">
        <div class="gh-card"><h3>Recent issues</h3>${issueList(issues.recent)}</div>
        <div class="gh-card"><h3>Recent pull requests</h3>${pullList(pulls.recent)}</div>
      </div>
      <div class="gh-two-col">
        <div class="gh-card"><h3>Recent merged contributions</h3>${pullList(mergedContributions, true)}</div>
        <div class="gh-card"><h3>Community activity</h3><p class="gh-empty">${escapeHTML(
          repository.private
            ? "This repository is private. Stars, forks, watchers and public issue activity therefore describe a private project, not a public community size."
            : "Current issue and pull-request totals are shown above. Historical closure and merge trends are not calculated from this snapshot alone.",
        )}</p><p class="gh-card__note">GitHub counts repository activity only. Website downloads and app installs are not community activity.</p></div>
      </div>
      <div class="gh-note">Issue closure trends and pull-request merge trends require a historical event series. This cache stores current totals and recent items, so no trend line or average is invented.</div>
    </section>

    <section class="gh-section" aria-labelledby="gh-release-history">
      <div class="gh-section-head">
        <div><p class="gh-kicker">05 / Release history</p><h2 id="gh-release-history">Publication dates and channels.</h2></div>
        <p class="gh-section-copy">Drafts are excluded. Stable and pre-release counts use GitHub’s own <code>prerelease</code> flag, not a version-number guess.</p>
      </div>
      <div class="gh-card">
        ${
          releaseRows.length
            ? `<div class="gh-table-wrap"><table class="gh-table">
                <caption>Published GitHub releases</caption>
                <thead><tr><th scope="col">Version</th><th scope="col">Channel</th><th scope="col">Published</th><th scope="col">Assets</th><th scope="col">Downloads</th></tr></thead>
                <tbody>${releaseRows
                  .map(
                    (row) =>
                      `<tr>${row.map((cell) => `<td>${escapeHTML(cell)}</td>`).join("")}</tr>`,
                  )
                  .join("")}</tbody>
              </table></div>`
            : `<p class="gh-empty">No published GitHub releases were returned.</p>`
        }
        <p class="gh-card__note">${escapeHTML(releases.frequencyNote)}</p>
      </div>
      <div class="gh-note">Only GitHub Releases appear here. The website’s AniOS 2.0 and 2.1 downloads are managed by the separate release pipeline and are not represented as GitHub release dates or counters.</div>
    </section>

    <footer class="gh-method">
      <p class="gh-kicker">Method &amp; limits</p>
      <div class="gh-method-grid">
        <div><h3>Source</h3><p>GitHub REST API v2022-11-28, normalized at build time. The browser reads only this cached JSON.</p></div>
        <div><h3>Refresh</h3><p>${escapeHTML(
          data.cache?.ttlMinutes || 30,
        )}-minute target, refreshed by GitHub Actions. A failed refresh keeps the previous successful snapshot.</p></div>
        <div><h3>Downloads</h3><p>Cumulative asset <code>download_count</code> events, not unique users, verified installations or active devices.</p></div>
        <div><h3>Visibility</h3><p>${escapeHTML(
          visibilityLabel(data),
        )}. Watchers are subscribers. No GitHub token is present in this page or its JavaScript.</p></div>
      </div>
    </footer>
  `;
};

const render = (root, data, options = {}) => {
  const mode = root.dataset.statsMode;
  root.innerHTML =
    mode === "compact"
      ? compactMarkup(data, { ...options, pageURL: root.dataset.statsPageUrl })
      : dashboardMarkup(data, options);
  root.setAttribute("aria-busy", "false");
  root.classList.add("is-ready");
};

const renderError = (root, message) => {
  const compact = root.dataset.statsMode === "compact";
  root.innerHTML = `
    <div class="gh-error" role="alert">
      <p class="gh-kicker">${compact ? "Statistics unavailable" : "Dashboard unavailable"}</p>
      <h2>${compact ? "The repository snapshot could not be loaded." : "No statistics were substituted."}</h2>
      <p>The cached JSON could not be read. The page is showing an error state rather than invented numbers.</p>
      <button class="btn btn--ghost btn--sm" type="button" data-gh-retry>Try again</button>
      <p class="gh-error__detail">${escapeHTML(message || "Unknown fetch error")}</p>
    </div>`;
  root.setAttribute("aria-busy", "false");
  root.classList.add("is-error");
  root.querySelector("[data-gh-retry]")?.addEventListener("click", () => load(root, { force: true }));
};

const readBrowserCache = () => {
  try {
    const cached = JSON.parse(localStorage.getItem(CACHE_KEY) || "null");
    if (!cached?.data?.generatedAt || !cached.data.repository || !cached.data.downloads) return null;
    return cached;
  } catch {
    return null;
  }
};

const saveBrowserCache = (data) => {
  try {
    localStorage.setItem(CACHE_KEY, JSON.stringify({ savedAt: new Date().toISOString(), data }));
  } catch {}
};

const load = async (root, { force = false } = {}) => {
  if (root.dataset.loading === "true") return;
  root.dataset.loading = "true";
  root.setAttribute("aria-busy", "true");
  root.classList.remove("is-error");

  const cached = readBrowserCache();
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 10_000);

  try {
    const response = await fetch(root.dataset.statsUrl, {
      signal: controller.signal,
      cache: force ? "reload" : "no-cache",
      headers: { Accept: "application/json" },
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const data = await response.json();
    if (!data?.generatedAt || !data.repository || !data.downloads || !data.releases) {
      throw new Error("The cached statistics file has an unexpected shape.");
    }
    saveBrowserCache(data);
    render(root, data);
  } catch (error) {
    if (cached?.data) {
      render(root, cached.data, { offline: true });
    } else {
      renderError(root, error?.name === "AbortError" ? "Request timed out." : error?.message);
    }
  } finally {
    clearTimeout(timer);
    root.dataset.loading = "false";
  }
};

const init = () => {
  const roots = [...document.querySelectorAll("[data-github-stats]")];
  for (const root of roots) {
    if (root.dataset.statsMode === "compact" && "IntersectionObserver" in window) {
      let loaded = false;
      const loadOnce = () => {
        if (loaded) return;
        loaded = true;
        observer.disconnect();
        clearTimeout(fallback);
        load(root);
      };
      const observer = new IntersectionObserver(
        (entries) => {
          if (entries.some((entry) => entry.isIntersecting)) loadOnce();
        },
        { rootMargin: "240px 0px" },
      );
      // Do not leave a permanent skeleton if the island is never intersected
      // (for example in a background tab or a browser without reliable IO).
      const fallback = setTimeout(loadOnce, 2500);
      observer.observe(root);
    } else {
      load(root);
    }
  }
};

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", init, { once: true });
} else {
  init();
}
