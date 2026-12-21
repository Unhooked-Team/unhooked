/// The script that runs inside the Instagram page.
///
/// What it does:
///   1. Adds CSS that hides what the user switched off, and draws the Settings gear.
///   2. Refuses moves to blocked addresses that happen inside the page
///      (Instagram changes "page" without loading a new one, so Swift never sees those).
///   3. Keeps the Reel viewer in chats to the one Reel that was opened.
///   4. Tells the app about moves between pages, for the app's own swipe-back.
///   5. Takes suggested posts and ads out of the feed's data before Instagram draws them.
///   6. Tells the app where a pull down may reload the page.
///
/// How it is built, and why (rewritten 6 Dec 2026):
///   The first version re-checked the whole page every time Instagram changed anything,
///   which on a feed or a chat is many times a second. That kept the page busy, and a busy
///   page cannot answer the finger: scrolling stalled and the feed fell behind.
///   Now the work is split in two:
///     - "watch": runs on every change, but only looks at the pieces that were just added.
///     - "tick":  the slow housekeeping (gear, banner, colours), a few times a second at most.
///
/// It only hides elements, checks addresses and reads short labels such as "Ad".
/// It never reads messages, captions or passwords. (One exception, on request: "Copy" in the Lab's
/// press-and-hold menu reads the words of the message being copied.)
enum GuardScript {
    static let source = #"""
    (function () {
      'use strict';
      if (!/(^|\.)instagram\.com$/.test(location.hostname)) { return; }
      if (window.__unhooked) { return; }
      window.__unhooked = true;

      var rules = __UNHOOKED_RULES__;
      var home = rules.home || '/';
      // With Unhooked's own bottom bar, Instagram's bar is hidden and needs no gear.
      var ownBar = !!rules.ownBar;
      // The Liquid Glass bar's height plus its gap to the screen's edge (see GlassBottomBar in the app).
      var glassRoom = window.screen && screen.height >= 812 ? 86 : 74;
      var gear = ownBar ? null : (rules.settingsButton || null);
      var GEAR = 'a[data-unhooked-gear][data-unhooked-gear]';
      var bannerTexts = rules.hideFixedWithText || [];
      var articleTexts = rules.hideArticlesWithText || [];
      var dmReels = rules.dmReels || 'one';

      function tellApp(message) {
        try { window.webkit.messageHandlers.unhooked.postMessage(message); } catch (e) {}
      }
      function inChats() { return location.pathname.indexOf('/direct/') === 0; }

      // ---------------------------------------------------------------- feed data

      // Instagram's feed arrives as data: a list of items, each one a post from someone you follow,
      // a suggested post or an ad. The unwanted items are taken out of that list before Instagram
      // draws anything.
      // Hiding a post after it is drawn does not work in the feed. Instagram's list keeps its own
      // record of how tall every post is. A post that suddenly has no height throws that record off,
      // and the list jumps, shows empty stretches and loses its place (measured 6 Dec 2026).
      // Worst was hiding "every post that contains a video" with CSS: Instagram takes the video out
      // of a post that is not on screen, so the post no longer matched and came back, got its video
      // back, was hidden again, and so on. Posts jumped by one post's height several times a second
      // (seen on the phone and reproduced in the gesture tests, 7 Dec 2026).
      // So nothing in the feed is hidden with CSS any more.
      var drop = {};
      (rules.dropFeedItems || []).forEach(function (kind) { drop[kind] = true; });
      var FEED = 'xdt_api__v1__feed__timeline__connection';
      var feedStats = { pages: 0, removed: 0, ended: false };
      var emptyPages = 0;
      function unwanted(node) {
        if (!node || typeof node !== 'object') { return false; }
        if (drop.all) { return true; }
        var story = node.explore_story;
        if (drop.ad && (node.ad || (story && story.ad))) { return true; }
        if (drop.suggested && (story || node.suggested_users)) { return true; }
        var media = node.media;
        if (drop.video && media && hasVideo(media)) { return true; }
        if (drop.ai && media && media.ai_label_info) { return true; }
        return false;
      }
      // media_type: 1 is a photo, 2 a video, 8 a set of several ("carousel"). A set counts when any part is a video.
      function hasVideo(media) {
        if (media.media_type === 2 || media.product_type === 'clips' || media.video_versions) { return true; }
        var parts = media.carousel_media;
        if (Array.isArray(parts)) {
          for (var i = 0; i < parts.length; i++) {
            if (parts[i] && (parts[i].media_type === 2 || parts[i].video_versions)) { return true; }
          }
        }
        return false;
      }
      var keptSoFar = 0;
      var keeper = null;
      // The post to keep when everything would go: one from someone you follow if there is one,
      // else a suggested one, an ad only as the last resort. It needs a post code to be hidden by.
      function pickKeeper(edges) {
        var best = null;
        for (var i = 0; i < edges.length; i++) {
          var node = edges[i] && edges[i].node;
          if (!node) { continue; }
          var media = node.media || (node.explore_story && node.explore_story.media) || null;
          var rank = node.media ? 3 : node.explore_story ? 2 : 1;
          var code = media && typeof media.code === 'string' ? media.code : null;
          if (!code) { rank = 0; }
          if (!best || rank > best.rank) { best = { edge: edges[i], code: code, rank: rank }; }
        }
        return best || { edge: edges[0], code: null, rank: 0 };
      }
      function hidePost(code) {
        if (!/^[\w-]+$/.test(code)) { return; }
        var parent = document.head || document.documentElement;
        if (!parent) { return; }
        var style = document.createElement('style');
        style.textContent = 'article:has(a[href*="/' + code + '/"]) { display: none !important; }';
        parent.appendChild(style);
      }
      function trimFeed(feed) {
        var edges = feed && feed.edges;
        if (!Array.isArray(edges) || !edges.length) { return; }
        var kept = edges.filter(function (edge) { return !unwanted(edge && edge.node); });
        feedStats.pages += 1;
        keptSoFar += kept.length;
        if (kept.length === edges.length) { emptyPages = 0; return; }
        feedStats.removed += edges.length - kept.length;
        var real = kept.length;
        // A feed with nothing in it at all makes Instagram give up on the feed: it shows a page of
        // accounts to follow and never asks for the next batch, where the real posts may be
        // (seen on the phone, 7 Dec 2026). So when the very first batch would be emptied, one post
        // stays in the data to keep the feed going, and that one post is hidden on the page.
        // It is the first thing in the list and hidden from the start, so nothing jumps.
        if (!keptSoFar && !real && !keeper) {
          keeper = pickKeeper(edges);
          kept = [keeper.edge];
          if (keeper.code) { hidePost(keeper.code); }
          feedStats.keeper = keeper.code ? 'hidden' : 'shown';
        }
        feed.edges = kept;
        // The whole feed is switched off: there is nothing to fetch more of.
        if (drop.all && feed.page_info) {
          feed.page_info.has_next_page = false;
          feedStats.ended = true;
          return;
        }
        nudgeFeed();
        // Once you have seen everything from the people you follow, Instagram sends suggested posts
        // only, without end. Three pages in a row with nothing left means the feed is finished.
        // Say so, or Instagram would keep asking its servers for more.
        emptyPages = real ? 0 : emptyPages + 1;
        if (emptyPages >= 3 && feed.page_info) {
          feed.page_info.has_next_page = false;
          feedStats.ended = true;
        }
      }
      // Instagram decides whether to fetch the next batch each time the page scrolls. A batch that
      // comes back short leaves you at the end of the page with nothing to scroll, so it would never
      // decide again and the feed would sit on an empty stretch (measured 7 Dec 2026). Telling it
      // "the page scrolled" makes it look again, and it then fetches ahead as it normally would.
      var nudges = 0;
      function nudgeFeed() {
        [250, 800, 1600, 3000].forEach(function (delay) {
          setTimeout(function () {
            if (feedStats.ended || location.pathname !== home) { return; }
            nudges += 1;
            try { window.dispatchEvent(new Event('scroll')); } catch (e) {}
          }, delay);
        });
      }
      function findFeeds(value, depth) {
        if (!value || typeof value !== 'object' || depth > 16) { return; }
        if (Array.isArray(value)) {
          for (var i = 0; i < value.length; i++) { findFeeds(value[i], depth + 1); }
          return;
        }
        for (var key in value) {
          var inner = value[key];
          if (!inner || typeof inner !== 'object') { continue; }
          if (key === FEED) { trimFeed(inner); } else { findFeeds(inner, depth + 1); }
        }
      }
      if (Object.keys(drop).length && typeof JSON !== 'undefined') {
        // Every piece of feed data passes through JSON.parse, both the first page that comes inside
        // the web page and the later ones fetched while scrolling. Other data is passed on untouched.
        var parseJSON = JSON.parse;
        JSON.parse = function (text) {
          var value = parseJSON.apply(this, arguments);
          if (typeof text === 'string' && text.length > 500 && text.indexOf(FEED) !== -1) {
            try {
              if (value && value.data && value.data[FEED]) { trimFeed(value.data[FEED]); } else { findFeeds(value, 0); }
            } catch (e) {}
          }
          return value;
        };
        window.__unhookedFeed = feedStats;
      }

      // ---------------------------------------------------------------- blocked addresses

      var blocked = [];
      (rules.blockPaths || []).forEach(function (pattern) {
        try { blocked.push(new RegExp(pattern)); } catch (e) {}
      });
      function pathOf(url) {
        try { return new URL(String(url), location.href).pathname; } catch (e) { return null; }
      }
      function isBlocked(path) {
        if (!path) { return false; }
        for (var i = 0; i < blocked.length; i++) {
          if (blocked[i].test(path)) { return true; }
        }
        return false;
      }
      function goHome() {
        if (location.pathname !== home) { location.replace(home); }
      }

      // ---------------------------------------------------------------- CSS

      var GEAR_ICON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>';
      function gearImage(color) {
        return 'url("data:image/svg+xml,' + encodeURIComponent(GEAR_ICON.replace('COLOR', color)) + '")';
      }

      function addStyle() {
        if (document.getElementById('unhooked-style')) { return; }
        // One rule per selector, so one bad selector cannot break the rest.
        var lines = (rules.hide || []).map(function (selector) {
          return selector + ' { display: none !important; }';
        });
        // Rules that only apply on one kind of page, switched on by an attribute on <html>.
        (rules.pages || []).forEach(function (scope) {
          (scope.selectors || []).forEach(function (selector) {
            lines.push("html[data-unhooked-page~='" + scope.page + "'] " + selector + ' { display: none !important; }');
          });
          if (scope.note && scope.noteAfter) {
            // Pinned to the screen and taking up no room. As part of the page it made the page a
            // little taller than the screen, so the page could be dragged and the note moved with it.
            lines.push("html[data-unhooked-page~='" + scope.page + "'] " + scope.noteAfter + '::after { content: ' + JSON.stringify(scope.note) +
              '; position: fixed; left: 0; right: 0; top: 132px; padding: 0 32px; pointer-events: none; text-align: center; color: #8e8e8e; font: 15px -apple-system, system-ui, sans-serif; }');
          }
        });
        // A line under the feed once it has been cut short (see "feed data").
        if (rules.feedEndNote) {
          lines.push("html[data-unhooked-feed-end] main[role='main']::after { content: " + JSON.stringify(rules.feedEndNote) +
            '; display: block; padding: 40px 32px 120px; text-align: center; color: #8e8e8e; font: 15px -apple-system, system-ui, sans-serif; }');
        }
        // The Settings gear takes over the old Reels slot in the bottom bar. The link is tagged by
        // script (tagGear) and styled through the tag. Nothing is added to Instagram's page.
        if (gear) {
          lines.push(GEAR + ' { display: flex !important; width: 48px; height: 48px; background: ' + gearImage('#000000') + ' center / 24px 24px no-repeat; }');
          lines.push(GEAR + ' > * { visibility: hidden !important; }');
          lines.push('@media (prefers-color-scheme: dark) { ' + GEAR + ' { background-image: ' + gearImage('#ffffff') + '; } }');
        }
        // Things shaped like the "Use the app" banner are hidden the instant they appear, before any
        // script can look at them. hideBanners() then shows again whatever turns out not to be one.
        (rules.hideCandidates || []).forEach(function (selector) {
          lines.push(selector + ':not([data-unhooked-keep]) { display: none !important; }');
        });
        // Unhooked draws its own bottom bar, so Instagram's is taken out (tagged by tagBar below).
        if (ownBar) {
          lines.push('[data-unhooked-bar] { display: none !important; }');
          // The comments page keeps a strip free at the bottom for Instagram's bar, which is not there.
          // The column of comments (three boxes, one inside the other) is told to run all the way down,
          // so the "Add a comment" box sits at the bottom of the page and not 50 points above it.
          var column = "html[data-unhooked-comments] main[role='main'] > div:only-child";
          lines.push(column + ', ' + column + ' > div:only-child, ' + column + ' > div:only-child > div:only-child' +
            ' { height: calc(100vh - 45px - var(--unhooked-bar-room, 0px)) !important; }');
          // Lab, Liquid Glass bar: it floats over the page, so the page keeps that much room at its end.
          if (rules.glassBar) {
            lines.push('body::after { content: ""; display: block; height: var(--unhooked-bar-room, 0px); }');
          }
        }
        // App feel: no grey flash on taps, no "Open in new tab / Copy link" popup on a long press.
        lines.push('* { -webkit-tap-highlight-color: transparent; -webkit-touch-callout: none; }');
        // No blue focus box around a button after it is tapped (seen on the For you / Following picker).
        // Text boxes keep theirs; VoiceOver draws its own cursor and does not need it.
        lines.push(':focus:not(input):not(textarea):not([contenteditable="true"]) { outline: none !important; }');
        // While the app presses a button in one of Instagram's little menus (press and hold a message), unseen.
        lines.push('html[data-unhooked-quiet] [role="dialog"] { visibility: hidden !important; }');
        // Press and hold a message (Lab): the words of messages cannot be selected, as in Instagram's app.
        // Otherwise iOS starts selecting while the finger rests: the magnifying loupe, then "Copy, Look Up".
        // The message box and other boxes you type in keep selection.
        if (rules.holdMenu) {
          lines.push('html[data-unhooked-chatpage] body :not(input):not(textarea):not([contenteditable]):not([contenteditable] *) { -webkit-user-select: none !important; user-select: none !important; }');
          // WebKit passes "none" down to everything inside, so the boxes you type in get selection back.
          lines.push('html[data-unhooked-chatpage] [contenteditable], html[data-unhooked-chatpage] [contenteditable] *, html[data-unhooked-chatpage] input, html[data-unhooked-chatpage] textarea { -webkit-user-select: text !important; user-select: text !important; }');
          // The website's React, Reply and "..." buttons beside a tapped message are not in Instagram's app,
          // where holding the message does all three. Hidden, not removed: the app still presses them.
          lines.push('html[data-unhooked-chatpage] [aria-label="Message actions"] { visibility: hidden !important; }');
        }
        // A reaction under a message, as in Instagram's app (measured on W's phone, 20 Dec 2026): a 29 x 24
        // pill in the bubble's own colour (not grey) with the ring of page colour, 5 points in from the
        // bubble's edge, overlapping it by 7 points, and room below it before the next message (71 points
        // from message to message instead of the website's 52). See markReactions.
        lines.push('[data-unhooked-react] { min-height: 28px !important; min-width: 33px !important; padding: 0 4px !important; border-radius: 14px !important; box-sizing: border-box !important; justify-content: center !important; align-items: center !important; margin-left: 3px !important; background-color: rgb(239, 239, 239) !important; }');
        lines.push('html.__fb-dark-mode [data-unhooked-react] { background-color: rgb(37, 40, 46) !important; }');
        lines.push('[data-unhooked-react] span { font-size: 13px !important; line-height: 15px !important; height: auto !important; width: auto !important; }');
        lines.push('[data-unhooked-react-shift] { transform: translateY(-13px) !important; }');
        lines.push('[data-unhooked-react-room] { margin-bottom: 19px !important; }');
        lines.push('[data-unhooked-react-hidden] { visibility: hidden !important; }');
        // A tap counts at once. Without this the page may wait a third of a second to see whether a
        // second tap follows (double tap to zoom, which an app does not have).
        lines.push('html { touch-action: manipulation; }');
        // A long press on a picture or a link would lift it off the page to be dragged, as in Safari.
        lines.push('img, a, svg { -webkit-user-drag: none; }');
        // Things this script hides by tagging them.
        lines.push('[data-unhooked-typing], [data-unhooked-hidden] { display: none !important; }');
        if (rules.greyscale) {
          lines.push('html { filter: grayscale(1) !important; }');
        }
        // Chats closer to Instagram's app (measured against it on W's phone, 9 Dec 2026). The message
        // bubbles: 16 px text instead of 15 and a little more room inside, so a one-line bubble is
        // 41 points tall like the app's, not 36.
        var bubble = '[role="button"] > [role="none"] > div > [role="presentation"]';
        lines.push(bubble + ' { padding: 9.5px 12px !important; }');
        lines.push(bubble + ' [dir="auto"] { font-size: 16px !important; line-height: 21px !important; }');
        // The website keeps 96 points free beside every bubble for buttons that only show when a mouse
        // is over it, so lines wrap early. Here that room gives way, and a bubble may use 85% of the row.
        lines.push('[role="group"] div:has(> [role="article"]) > div:not([role="article"]) { flex-shrink: 10 !important; min-width: 0 !important; }');
        lines.push('[role="group"] [role="article"] { max-width: 90% !important; flex-shrink: 0 !important; }');
        // The column for the other person's little picture: 35 points on the website, 40 in the app, so
        // their bubbles start 56 points from the screen's edge like the app's, not 51 (W's phone, 21 Dec).
        lines.push('[role="group"] > div > div > div:first-child:not(:has([role="article"])):has(+ div [role="article"]) { width: 40px !important; min-width: 40px !important; flex: 0 0 40px !important; }');
        // Reels and posts sent in a chat, as in the app (measured against it on W's phone, 11 Dec 2026):
        // a 160 by 284 point card (the website draws 200 by 356), a small header, a big play button in
        // the middle, and a round share button beside the card (see markShareCards).
        lines.push('[data-unhooked-sc] { width: 160px !important; height: 284px !important; max-width: none !important; min-width: 0 !important; }');
        lines.push('img[data-unhooked-sc] { object-fit: cover !important; }');
        lines.push('[data-unhooked-sc-frame] { position: relative !important; border-radius: 16px !important; }');
        lines.push('[data-unhooked-sc-frame]::after { content: ""; position: absolute; left: 50%; top: 50%; width: 28px; height: 32px; margin: -16px 0 0 -12px;' +
          ' background: url("data:image/svg+xml;utf8,<svg xmlns=%27http://www.w3.org/2000/svg%27 viewBox=%270 0 24 28%27><path d=%27M3 2.6v22.8a1.6 1.6 0 0 0 2.4 1.3l17.6-11.4a1.6 1.6 0 0 0 0-2.6L5.4 1.3A1.6 1.6 0 0 0 3 2.6z%27 fill=%27white%27/></svg>") center / contain no-repeat;' +
          ' filter: drop-shadow(0 1px 4px rgba(0, 0, 0, 0.35)); pointer-events: none; z-index: 2; }');
        lines.push('[data-unhooked-sc-av] { width: 22px !important; height: 22px !important; min-width: 22px !important; }');
        lines.push('[data-unhooked-sc-frame] svg[aria-label="Clip"] { width: 20px !important; height: 20px !important; }');
        lines.push('[data-unhooked-sc-art] { position: relative !important; }');
        lines.push('[data-unhooked-sc-tight] { margin-top: -3px !important; }');
        lines.push('[data-unhooked-sc-share] { position: absolute; top: 50%; width: 32px; height: 32px; margin-top: -16px; border-radius: 50%;' +
          ' background: rgb(239, 239, 239); color: rgb(0, 0, 0); display: flex; align-items: center; justify-content: center; z-index: 3; cursor: pointer; }');
        lines.push('html.__fb-dark-mode [data-unhooked-sc-share] { background: rgb(38, 38, 38); color: rgb(245, 245, 245); }');
        lines.push('[data-unhooked-sc-share="left"] { right: calc(100% + 8px); }');
        lines.push('[data-unhooked-sc-share="right"] { left: calc(100% + 8px); }');
        lines.push('[data-unhooked-sc-share] svg { width: 17px; height: 17px; display: block; }');
        // A Reel opened from a chat, as in the app (W's screenshots, 20 Dec 2026). The keyboard leaves the
        // Reel where it is and dims it, instead of squeezing it into a small box (see fitViewer), and the
        // reply pill is Instagram's dark grey, 15 points in from the sides and 31 points over the bottom.
        lines.push('html[data-unhooked-viewer-kb] [data-unhooked-viewer] { height: var(--unhooked-viewer-h) !important; max-height: none !important; min-height: var(--unhooked-viewer-h) !important; flex: none !important; margin-bottom: calc(0px - var(--unhooked-viewer-shrink)) !important; }');
        lines.push('html[data-unhooked-viewer-kb] [data-unhooked-vfix] { width: var(--unhooked-viewer-w) !important; max-width: none !important; min-width: var(--unhooked-viewer-w) !important; height: var(--unhooked-viewer-h) !important; max-height: none !important; min-height: var(--unhooked-viewer-h) !important; aspect-ratio: auto !important; flex: none !important; }');
        lines.push('html[data-unhooked-viewer-kb] [data-unhooked-viewer] video { filter: brightness(0.45); transition: filter 0.2s; }');
        lines.push('[data-unhooked-viewer-bar] { margin-bottom: calc(var(--unhooked-bar-mb, 0px) + 19px) !important; }');
        lines.push('html[data-unhooked-viewer-kb] [data-unhooked-viewer-bar] { margin-bottom: calc(var(--unhooked-bar-mb, 0px) + 4px) !important; }');
        lines.push('html.__fb-dark-mode [data-unhooked-viewer-bar] { background-color: rgb(24, 28, 31) !important; }');
        // Under the pill Instagram's viewer is black to the bottom edge; ours showed the chat's colour there
        // (the box's 42 point lift belongs to the layer that holds the viewer). Only while a viewer is in it.
        lines.push('[data-unhooked-composer]:has([data-unhooked-viewer]) { background-color: #000 !important; }');
        // The message box: a filled pill with no outline, as in the app (see markComposer).
        // Light or dark comes from the class Instagram itself puts on the page, so a switch shows at once.
        lines.push('[data-unhooked-pill] { background-color: rgb(239, 239, 239) !important; }');
        lines.push('html.__fb-dark-mode [data-unhooked-pill] { background-color: rgb(38, 38, 38) !important; }');
        lines.push('[data-unhooked-pill-edge] { border-color: transparent !important; position: relative !important; }');
        // The round camera button at the left of the box (see markComposer).
        lines.push('[data-unhooked-pill][data-unhooked-cam-room] { padding-left: 46px !important; }');
        lines.push('[data-unhooked-cam] { position: absolute; left: 5px; top: 50%; transform: translateY(-50%); width: 34px; height: 34px;' +
          ' border-radius: 50%; border: 0; padding: 0; margin: 0; background: rgb(74, 93, 249); color: #fff; display: flex;' +
          ' align-items: center; justify-content: center; z-index: 2; }');
        lines.push('[data-unhooked-cam] svg { width: 20px; height: 20px; display: block; }');
        // The chat's header as in the app: back and info in round glass buttons, a chevron after the
        // name, the pin of the pinned bar in a circle (see markHeader).
        lines.push('[data-unhooked-round] { width: 44px !important; height: 44px !important; min-width: 44px !important; padding: 0 !important;' +
          ' border-radius: 50% !important; display: flex !important; align-items: center !important; justify-content: center !important;' +
          ' box-sizing: border-box !important; background: rgba(255, 255, 255, 0.8) !important; border: 0.5px solid rgba(0, 0, 0, 0.1) !important;' +
          ' box-shadow: 0 1px 6px rgba(0, 0, 0, 0.08) !important; -webkit-backdrop-filter: blur(14px); backdrop-filter: blur(14px); }');
        lines.push('html.__fb-dark-mode [data-unhooked-round] { background: rgba(255, 255, 255, 0.1) !important; border-color: rgba(255, 255, 255, 0.16) !important; box-shadow: none !important; }');
        lines.push('[data-unhooked-round="back"] svg { display: none !important; }');
        lines.push('[data-unhooked-round="call"] { margin-right: 12px !important; cursor: pointer; flex-shrink: 0 !important; }');
        lines.push('[data-unhooked-round="call"] svg { width: 24px; height: 24px; display: block; }');
        lines.push('[data-unhooked-round="back"]::before { content: ""; width: 12px; height: 12px; margin-left: 5px; border-left: 2.5px solid currentColor;' +
          ' border-bottom: 2.5px solid currentColor; border-radius: 1px; transform: rotate(45deg); }');
        lines.push('[data-unhooked-name]::after { content: "\u203A"; margin-left: 6px; font-weight: 400; opacity: 0.55; }');
        lines.push('[data-unhooked-pin] { width: 32px !important; height: 32px !important; min-width: 32px !important; border-radius: 50% !important;' +
          ' display: flex !important; align-items: center !important; justify-content: center !important; background: rgba(0, 0, 0, 0.07) !important; }');
        lines.push('html.__fb-dark-mode [data-unhooked-pin] { background: rgba(0, 0, 0, 0.55) !important; }');
        // And it sits clear of the iPhone's home bar while the keyboard is down, 42 points from the
        // bottom like the app's. (With the keyboard up the app switches this off, see liveSlide.)
        // Not from env(safe-area-inset-bottom): the page stops being told about the home bar the moment
        // the app slides it up, and the box dropped half way. Every iPhone with a home bar is at least
        // 812 points tall; the ones with a Home button are shorter and get nothing extra.
        if (window.screen && screen.height >= 812) {
          lines.push('[data-unhooked-composer]:not([data-unhooked-composer-typing]) { padding-bottom: 42px !important; }');
        }
        if (rules.liveKeyboard) {
          lines.push('[data-unhooked-live]::after { content:""; flex:0 0 var(--unhooked-room); }');
          lines.push('[data-unhooked-live-clip] { overflow-y: clip !important; }');
        }
        var css = lines.join('\n');
        var parent = document.head || document.documentElement;
        if (!parent) { return; }
        var style = document.createElement('style');
        style.id = 'unhooked-style';
        style.textContent = css;
        parent.appendChild(style);
      }
      addStyle();
      document.addEventListener('DOMContentLoaded', addStyle);

      // Tell the CSS which kind of page we are on.
      var scopes = [];
      (rules.pages || []).forEach(function (scope) {
        try { scopes.push({ page: scope.page, pattern: new RegExp(scope.path) }); } catch (e) {}
      });
      var lastPage = null;
      var lastFeedEnd = false;
      var lastThread = '';
      var lastComments = false;
      var lastChatPage = false;
      function markPage() {
        var root = document.documentElement;
        if (!root) { return; }
        var names = scopes.filter(function (s) { return s.pattern.test(location.pathname); })
          .map(function (s) { return s.page; }).join(' ');
        if (names !== lastPage) {
          lastPage = names;
          root.setAttribute('data-unhooked-page', names);
        }
        var comments = /\/comments\/?$/.test(location.pathname);
        if (comments !== lastComments && root.removeAttribute) {
          lastComments = comments;
          if (comments) { root.setAttribute('data-unhooked-comments', '1'); } else { root.removeAttribute('data-unhooked-comments'); }
        }
        var chat = /^\/direct\/t\/(\d+)/.exec(location.pathname);
        var thread = chat ? chat[1] : '';
        if (!!chat !== lastChatPage && root.removeAttribute) {
          lastChatPage = !!chat;
          if (chat) { root.setAttribute('data-unhooked-chatpage', ''); } else { root.removeAttribute('data-unhooked-chatpage'); }
        }
        if (thread !== lastThread) {
          lastThread = thread;
          tellApp({ type: 'chat', thread: thread });
        }
        var feedEnd = feedStats.ended && location.pathname === home;
        if (feedEnd !== lastFeedEnd && root.removeAttribute) {
          lastFeedEnd = feedEnd;
          if (feedEnd) { root.setAttribute('data-unhooked-feed-end', '1'); } else { root.removeAttribute('data-unhooked-feed-end'); }
        }
      }
      markPage();
      document.addEventListener('DOMContentLoaded', markPage);

      // ---------------------------------------------------------------- tick: slow housekeeping

      // Floating banners such as "Use the app", found by their button text.
      var candidates = (rules.hideCandidates || []).join(', ');
      function hideBanners() {
        if (!bannerTexts.length) { return; }
        // Hidden on sight by the CSS. Anything among them that is not a banner comes back.
        if (candidates) {
          var hiddenOnSight = document.querySelectorAll(candidates);
          for (var c = 0; c < hiddenOnSight.length; c++) {
            if (hiddenOnSight[c].hasAttribute('data-unhooked-keep')) { continue; }
            var labels = hiddenOnSight[c].querySelectorAll('button');
            var isBanner = false;
            for (var l = 0; l < labels.length; l++) {
              if (bannerTexts.indexOf((labels[l].textContent || '').trim()) !== -1) { isBanner = true; }
            }
            if (!isBanner) { hiddenOnSight[c].setAttribute('data-unhooked-keep', '1'); }
          }
        }
        var buttons = document.querySelectorAll('button');
        for (var i = 0; i < buttons.length; i++) {
          if (buttons[i].childElementCount) { continue; }
          var text = (buttons[i].textContent || '').trim();
          if (bannerTexts.indexOf(text) === -1) { continue; }
          var el = buttons[i];
          while (el && el !== document.body) {
            if (getComputedStyle(el).position === 'fixed') {
              el.setAttribute('data-unhooked-hidden', '1');
              break;
            }
            el = el.parentElement;
          }
        }
      }

      // Route changes can overlap. Only the latest page needs fast checks.
      // Keep a slower safety pass for text-only changes outside the observer.
      var bannerRound = 0, bannersDirty = true, lastSweep = 0;
      function sweepBanners() {
        var now = Date.now();
        if (!bannersDirty && now - lastSweep < 2400) return;
        bannersDirty = false;
        lastSweep = now;
        hideBanners();
        hideGroups();
      }
      function bannerBurst() {
        var round = ++bannerRound;
        bannersDirty = true;
        if (!bannerTexts.length && !groupHeadings.length && !callOn) return;
        [60, 160, 320, 520, 800, 1200, 1800, 2600].forEach(function (delay) {
          setTimeout(function () {
            if (round !== bannerRound) return;
            sweepBanners();
            placeCall();
          }, delay);
        });
      }

      // ---- call button in a chat
      // Instagram's phone site has no call button. Unhooked adds one next to the (i) at the top of
      // a chat. It is part of the page (it moves with the page when you swipe back), but it is hung
      // on the page as a whole, not put in between Instagram's own buttons: Instagram redraws
      // those, and a stranger among them can break the redraw. Its place is measured from the (i).
      var callOn = !!rules.callButton;
      var callEl = null;
      var PHONE_ICON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72 12.84 12.84 0 0 0 .7 2.81 2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45 12.84 12.84 0 0 0 2.81.7A2 2 0 0 1 22 16.92z"/></svg>';
      // Who the open chat is with: the name and picture in the chat's top bar. Used on the call screen.
      function chatPeer() {
        var info = document.querySelector("svg[aria-label='Conversation information']");
        var bar = info;
        for (var i = 0; bar && i < 8; i++) {
          bar = bar.parentElement;
          if (bar && bar.getBoundingClientRect().width > window.innerWidth * 0.8) { break; }
        }
        if (!bar) { return { name: '', picture: '' }; }
        var img = bar.querySelector('img');
        var name = '';
        var walker = document.createTreeWalker(bar, NodeFilter.SHOW_TEXT);
        var node;
        while ((node = walker.nextNode())) {
          var text = (node.nodeValue || '').trim();
          // Not the name of an icon (the arrow's picture carries the word "Back").
          var holder = node.parentElement;
          if (!text || text === 'Back' || (holder && holder.closest && holder.closest('svg'))) { continue; }
          name = text.slice(0, 60);
          break;
        }
        return { name: name, picture: img ? img.src : '' };
      }

      function placeCall() {
        if (!callOn || !document.body) { return; }
        if (!/^\/direct\/t\/\d+/.test(location.pathname)) {
          if (callEl && callEl.isConnected) { callEl.remove(); }
          return;
        }
        if (!callEl) {
          callEl = document.createElement('div');
          callEl.id = 'unhooked-call';
          callEl.setAttribute('aria-label', 'Call');
          callEl.setAttribute('role', 'button');
          callEl.setAttribute('data-unhooked-round', 'call');
          callEl.innerHTML = PHONE_ICON;
          callEl.addEventListener('click', function (event) {
            event.preventDefault();
            event.stopPropagation();
            var box = callEl.getBoundingClientRect();
            tellApp({ type: 'callTap', x: box.left, y: box.top, w: box.width, h: box.height, peer: chatPeer() });
          });
        }
        // Inside Instagram's own header, just before the (i), so it comes and goes, slides and is
        // covered together with the header, and looks like the (i) next to it (data-unhooked-round).
        // It used to float on top and be moved into place a little later, so it lagged behind.
        var info = visibleIcon('Conversation information');
        var holder = info ? (info.closest("[role='button'], a, button") || info) : null;
        if (holder && holder.parentElement) {
          if (callEl.parentElement !== holder.parentElement || callEl.nextElementSibling !== holder) {
            holder.parentElement.insertBefore(callEl, holder);
          }
          callEl.style.cssText = '';
        } else if (!callEl.isConnected) {
          // The (i) was not found: a fixed place where it usually is.
          callEl.style.cssText = 'position:fixed;z-index:50;right:56px;top:6px;';
          document.body.appendChild(callEl);
        }
      }

      // Rows of suggested accounts ("Suggested for you" on a profile), found by their heading.
      // The row is the smallest box around the heading that also holds at least two Follow buttons.
      var groupHeadings = rules.hideGroupsWithHeading || [];
      function hideGroups() {
        if (!groupHeadings.length || !document.evaluate) { return; }
        for (var g = 0; g < groupHeadings.length; g++) {
          var found = document.evaluate('//*[not(*) and normalize-space(text())=' + JSON.stringify(groupHeadings[g]) + ']',
            document.body, null, 7, null);
          for (var i = 0; i < found.snapshotLength; i++) {
            var el = found.snapshotItem(i);
            if (el.closest('article') || el.closest('[data-unhooked-hidden]')) { continue; }
            var box = el.parentElement;
            var levels = 0;
            while (box && box !== document.body && box.tagName !== 'MAIN' && levels++ < 8) {
              var follows = 0;
              // On profiles the Follow "buttons" are not real buttons, only marked as such.
              var buttons = box.querySelectorAll("button, [role='button']");
              for (var b = 0; b < buttons.length; b++) {
                if ((buttons[b].textContent || '').trim() === 'Follow') { follows += 1; }
              }
              if (follows >= 2) {
                if (box.getBoundingClientRect().height < 900 && !box.querySelector("[role='tablist']")) {
                  box.setAttribute('data-unhooked-hidden', '1');
                }
                break;
              }
              box = box.parentElement;
            }
          }
        }
      }

      // Find the Reels link in Instagram's bottom bar and tag it as the gear.
      var gearSeen = false;
      function tagGear() {
        if (!gear) { return; }
        var links = document.querySelectorAll(gear.link);
        for (var i = 0; i < links.length; i++) {
          var link = links[i];
          if (link.hasAttribute('data-unhooked-gear')) { continue; }
          var el = link.parentElement;
          var levels = 0;
          while (el && el !== document.body && levels++ < 12) {
            if (getComputedStyle(el).position === 'fixed') {
              if (el.querySelector(gear.sibling)) { link.setAttribute('data-unhooked-gear', '1'); }
              break;
            }
            el = el.parentElement;
          }
        }
        if (!gearSeen && document.querySelector('a[data-unhooked-gear]')) {
          gearSeen = true;
          tellApp({ type: 'settingsButton', present: true });
        }
      }
      setTimeout(function () {
        if (ownBar) { return; }
        if (!gearSeen && (!gear || location.pathname === home)) {
          tellApp({ type: 'settingsButton', present: false });
        }
      }, 4000);

      // Tell the app what colour the page is at its top edge, so the strip behind the clock matches.
      function colorAt(y) {
        if (!document.elementFromPoint || typeof innerWidth !== 'number') { return null; }
        var el = document.elementFromPoint(Math.floor(innerWidth / 2), y);
        // Stop at <body>. Instagram's <html> is black and only shows while the page bounces at its ends.
        if (!el || el === document.documentElement) { el = document.body; }
        while (el && el !== document.documentElement) {
          var color = getComputedStyle(el).backgroundColor;
          var parts = color ? color.match(/[\d.]+/g) : null;
          if (parts && parts.length >= 3 && (parts.length < 4 || parseFloat(parts[3]) > 0.95)) { return color; }
          el = el.parentElement;
        }
        return null;
      }
      var lastColor = '';
      function reportColors() {
        var top = colorAt(1);
        if (top && top !== lastColor) {
          lastColor = top;
          tellApp({ type: 'colors', top: top, bottom: top });
        }
      }

      // While the keyboard is up, hide Instagram's bottom bar so it can never sit on top of the page.
      function isTyping(el) {
        if (!el || !el.tagName) { return false; }
        if (el.tagName === 'TEXTAREA' || el.isContentEditable) { return true; }
        return el.tagName === 'INPUT' && !/^(checkbox|radio|file|button|submit|range|color)$/i.test(el.type || '');
      }
      function bottomBar() {
        var el = document.querySelector("a[href='/direct/inbox/']");
        while (el && el !== document.body) {
          if (getComputedStyle(el).position === 'fixed') { return el; }
          el = el.parentElement;
        }
        return null;
      }
      var barHidden = false;
      function syncBarWithTyping() {
        if (ownBar) { return; }
        var typing = isTyping(document.activeElement);
        if (typing === barHidden) { return; }
        barHidden = typing;
        if (typing) {
          var bar = bottomBar();
          if (bar) { bar.setAttribute('data-unhooked-typing', '1'); }
        } else {
          var hidden = document.querySelectorAll('[data-unhooked-typing]');
          for (var i = 0; i < hidden.length; i++) { hidden[i].removeAttribute('data-unhooked-typing'); }
        }
      }
      document.addEventListener('focusin', syncBarWithTyping, true);
      document.addEventListener('focusout', function () { setTimeout(syncBarWithTyping, 0); }, true);

      // ---- Unhooked's own bottom bar (drawn by the app, outside the page)
      // The page's part: hide Instagram's bar, tell the app when a bar belongs on screen and which
      // button is the current one, and go where the app's buttons say.
      var barEl = null;
      // Your own profile, as last seen. Instagram's bar is where it is read from, and the messages list has none.
      var profilePath = rules.profilePath || null;
      var avatar = rules.avatar || null;
      var messagesOnly = !!rules.messagesOnly;
      var lastBar = '';
      function tagBar() {
        if (!ownBar || (barEl && barEl.isConnected)) { return; }
        barEl = null;
        var link = document.querySelector("a[href='/direct/inbox/']");
        var el = link;
        var levels = 0;
        while (el && el !== document.body && levels++ < 12) {
          if (getComputedStyle(el).position === 'fixed') {
            if (el.querySelector("a[href='/explore/']")) {
              el.setAttribute('data-unhooked-bar', '1');
              barEl = el;
              // The last link in the bar is your own profile, with your picture in it.
              var links = el.querySelectorAll('a[href]');
              var last = links[links.length - 1];
              var picture = last ? last.querySelector('img') : null;
              if (last && picture) {
                profilePath = last.getAttribute('href');
                avatar = picture.getAttribute('src');
              }
            }
            break;
          }
          el = el.parentElement;
        }
      }
      // Unread messages, read off Instagram's own (hidden) bar: it puts a number or a small coloured dot
      // on its messages button. 0 when there is nothing new or the bar is not on this page.
      function unreadMessages() {
        if (!barEl || !barEl.isConnected) { return 0; }
        var link = barEl.querySelector("a[href='/direct/inbox/']");
        if (!link) { return 0; }
        var label = link.getAttribute('aria-label') || '';
        var inLabel = label.match(/(\d+)/);
        if (inLabel) { return parseInt(inLabel[1], 10) || 1; }
        var parts = link.querySelectorAll('div, span');
        for (var i = 0; i < parts.length; i++) {
          if (parts[i].childElementCount) { continue; }
          var text = (parts[i].textContent || '').trim();
          if (/^\d{1,2}\+?$/.test(text)) { return parseInt(text, 10) || 1; }
          var box = parts[i].getBoundingClientRect();
          if (!text && box.width >= 4 && box.width <= 14 && box.height >= 4 && box.height <= 14) {
            var colour = getComputedStyle(parts[i]).backgroundColor;
            if (colour && colour !== 'transparent' && colour !== 'rgba(0, 0, 0, 0)') { return 1; }
          }
        }
        return 0;
      }
      var hadBar = false;
      var movedAt = 0;
      // Where the page was before its latest move, and where it is now.
      var cameFrom = '';
      var nowAt = location.pathname;
      var watchBar = null;
      function moved() {
        if (live && live.path !== location.pathname) clearLive();
        movedAt = Date.now();
        cameFrom = nowAt;
        nowAt = location.pathname;
        // Look again once the grace period below is over.
        var move = movedAt;
        setTimeout(function () { if (move === movedAt) reportBar(); }, 2600);
        bannerBurst();
        // For a second, look many times: the bar should change in the same instant as the page does.
        if (watchBar) { clearInterval(watchBar); }
        if (!ownBar) return;
        var looks = 0;
        watchBar = setInterval(function () {
          looks += 1;
          reportBar();
          var inThread = isChat(location.pathname);
          if (looks >= 22 || (inThread && !barOver) ||
              (!inThread && barEl && barEl.isConnected)) {
            clearInterval(watchBar);
            watchBar = null;
          }
        }, 45);
      }
      // Is a chat what is on screen right now? The address changes before Instagram has redrawn.
      function chatOnScreen() {
        return !!document.querySelector("svg[aria-label='Conversation information']");
      }
      function isChat(path) { return /^\/direct\/t\//.test(path); }

      // The message box in a chat: its filled inside, its outline, and the full-width row around it
      // (the one that gets the room below it). Found from the box being typed in, by shape only.
      var composer = null, composerEdge = null, composerFill = null, camera = null;
      // Is the box on screen the one that was styled? After a voice message Instagram builds a new
      // inside in the same row, and it showed Instagram's own plain box until the chat was reopened
      // (W's phone, 10 Dec 2026). So the inside counts too, not only the row.
      function composerStyled() {
        if (!(composer && composer.isConnected && composer.getBoundingClientRect().height > 0 &&
          composerFill && composerFill.isConnected && composerEdge && composerEdge.isConnected)) return false;
        // The box you type in must still be the one inside the marked row (Instagram may build a new one).
        var editor = document.querySelector('[contenteditable="true"][role="textbox"]');
        return !editor || composerFill.contains(editor);
      }
      function unmarkOthers(attr, keep, also) {
        var marked = document.querySelectorAll('[' + attr + ']');
        for (var i = 0; i < marked.length; i++) {
          if (marked[i] === keep) continue;
          marked[i].removeAttribute(attr);
          for (var k = 0; k < also.length; k++) marked[i].removeAttribute(also[k]);
        }
      }
      function markComposer() {
        if (!isChat(location.pathname)) return;
        if (composerStyled()) { placeCamera(); return; }
        var editor = document.querySelector('[contenteditable="true"][role="textbox"]');
        if (!editor) return;
        var fill = null, edge = null, row = null;
        for (var el = editor.parentElement; el && el !== document.body; el = el.parentElement) {
          var cs = getComputedStyle(el);
          if (!fill) {
            if (cs.backgroundColor !== 'rgba(0, 0, 0, 0)' && parseFloat(cs.borderTopLeftRadius) >= 18) fill = el;
            continue;
          }
          if (!edge) {
            if (parseFloat(cs.borderTopWidth) >= 1 && parseFloat(cs.borderTopLeftRadius) >= 18) edge = el;
            continue;
          }
          if (el.getBoundingClientRect().width >= window.innerWidth - 1) { row = el; break; }
        }
        if (!row) return;
        // Only one box at a time carries the marks. Instagram sometimes builds the box again in another
        // row (after a Reel viewer, a voice message or a new chat), and an old row that kept its mark kept
        // its 42 point lift too: the box then stood twice as high, 85 points over the bottom with a gap
        // under it, and floated 40 points over the keyboard (W's phone, 20 Dec 2026).
        unmarkOthers('data-unhooked-composer', row, ['data-unhooked-composer-typing']);
        unmarkOthers('data-unhooked-pill', fill, ['data-unhooked-cam-room']);
        unmarkOthers('data-unhooked-pill-edge', edge, []);
        fill.setAttribute('data-unhooked-pill', '');
        edge.setAttribute('data-unhooked-pill-edge', '');
        // After a message is sent Instagram empties the box by script, and the keyboard is never told,
        // so the next message did not start with a capital letter (W's phone, 9 Dec 2026). The app
        // tells the keyboard instead (see "boxEmptied").
        if (!editor.__unhookedEmptyWatch && typeof MutationObserver === 'function') {
          var hadText = !!(editor.textContent || '').trim();
          editor.__unhookedEmptyWatch = new MutationObserver(function () {
            var has = !!(editor.textContent || '').trim();
            if (hadText && !has && document.activeElement === editor) tellApp({ type: 'boxEmptied' });
            hadText = has;
          });
          editor.__unhookedEmptyWatch.observe(editor, { childList: true, subtree: true, characterData: true });
        }
        composerEdge = edge;
        composerFill = fill;
        // The row's own room below the box, read once: once marked, the lift above is part of its padding.
        if (row.__unhookedBase === undefined) row.__unhookedBase = parseFloat(getComputedStyle(row).paddingBottom) || 0;
        row.setAttribute('data-unhooked-composer', '');
        if (composer !== row) setTimeout(function () { noteBox('box marked'); }, 400);
        composer = row;
        placeCamera();
      }
      // The app's round camera button. It works Instagram's own photo button underneath: its hidden
      // picture input, told to open the camera rather than the library (the capture attribute), or,
      // without one, the photo button itself. Added at the end of the outline, which Instagram never
      // reorders, and put back should Instagram redraw the box.
      function cameraInput() {
        var inputs = document.querySelectorAll('input[type="file"]');
        for (var i = 0; i < inputs.length; i++) { if (/image|jp|png/i.test(inputs[i].accept || '')) return inputs[i]; }
        return inputs[0] || null;
      }
      function placeCamera() {
        if (!composerEdge || !composerEdge.isConnected || !composerFill) return;
        // The room goes on the inside every time: a new inside (after a voice message) needs it too.
        if (camera && camera.parentElement === composerEdge) { composerFill.setAttribute('data-unhooked-cam-room', ''); return; }
        if (!camera) {
          camera = document.createElement('div');
          camera.setAttribute('role', 'button');
          camera.setAttribute('aria-label', 'Camera');
          camera.setAttribute('data-unhooked-cam', '');
          camera.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round">' +
            '<path d="M3 8.5A2.5 2.5 0 0 1 5.5 6h1.8l1.4-2h6.6l1.4 2h1.8A2.5 2.5 0 0 1 21 8.5v9a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5z"/>' +
            '<circle cx="12" cy="13" r="3.6"/></svg>';
          camera.addEventListener('click', function (event) {
            event.preventDefault();
            event.stopPropagation();
            var input = cameraInput();
            if (input) {
              input.setAttribute('capture', 'environment');
              input.click();
              setTimeout(function () { input.removeAttribute('capture'); }, 1500);
            } else {
              var add = document.querySelector('svg[aria-label="Add Photo or Video"]');
              if (add) (add.closest('[role="button"]') || add).click();
            }
          }, true);
        }
        composerEdge.appendChild(camera);
        composerFill.setAttribute('data-unhooked-cam-room', '');
      }

      // The chat's header: back and information as round buttons, a chevron after the name, and the
      // pinned bar's pin in a circle. Visible icons only (Instagram keeps a hidden copy of the header).
      var headerBack = null;
      function visibleIcon(label) {
        var icons = document.querySelectorAll('svg[aria-label="' + label + '"]');
        for (var i = 0; i < icons.length; i++) { if (icons[i].getBoundingClientRect().width > 0) return icons[i]; }
        return null;
      }
      function markHeader() {
        if (!isChat(location.pathname)) return;
        // Instagram keeps a hidden copy of the header and may swap the two: marks on the hidden one do not count.
        if (headerBack && headerBack.isConnected && headerBack.hasAttribute('data-unhooked-round') &&
            headerBack.getBoundingClientRect().width > 0) return;
        var back = visibleIcon('Back'), info = visibleIcon('Conversation information');
        if (!back) return;
        var backButton = back.closest('[role="button"], a') || back.parentElement;
        backButton.setAttribute('data-unhooked-round', 'back');
        headerBack = backButton;
        if (info) (info.closest('[role="button"], a') || info.parentElement).setAttribute('data-unhooked-round', 'info');
        // The name: the boldest line of text in the header, between the two buttons.
        var bar = backButton.parentElement;
        while (bar && bar !== document.body && !(info && bar.contains(info))) bar = bar.parentElement;
        if (bar && bar !== document.body) {
          var leaves = bar.querySelectorAll('span, div'), name = null;
          for (var j = 0; j < leaves.length && !name; j++) {
            var leaf = leaves[j];
            if (leaf.children.length || !(leaf.textContent || '').trim() || leaf.getBoundingClientRect().width === 0) continue;
            if ((parseInt(getComputedStyle(leaf).fontWeight, 10) || 400) >= 600) name = leaf;
          }
          if (name) name.setAttribute('data-unhooked-name', '');
        }
        var pin = visibleIcon('Pinned message icon');
        if (pin && pin.parentElement) pin.parentElement.setAttribute('data-unhooked-pin', '');
      }
      // How far the room below the box lifts it right now (0 while typing, or on an iPhone without a home bar).
      function composerLift() {
        if (!composer || !composer.isConnected) return 0;
        return Math.max(0, (parseFloat(getComputedStyle(composer).paddingBottom) || 0) - (composer.__unhookedBase || 0));
      }
      function liftComposer(on) {
        if (composer && composer.isConnected) composer.toggleAttribute('data-unhooked-composer-typing', !on);
      }
      // Set by wantsBar: the bar should lie over the page, which already runs to the bottom under it.
      var barOver = false;
      function wantsBar(path) {
        barOver = false;
        var justMoved = Date.now() - movedAt < 900;
        // Never inside a chat, a story or the login pages.
        if (/^\/(direct\/t|stories|accounts|challenge)\//.test(path)) {
          // Into a chat from the messages list: the list stays on screen for a moment while the chat
          // loads. The bar stays with it and goes in the instant the chat is drawn, not before.
          // Meanwhile the page grows to the chat's height behind the bar, so the chat is drawn in the
          // right place from its first frame.
          if (justMoved && isChat(path) && cameFrom.indexOf('/direct/') === 0 && !isChat(cameFrom) && !chatOnScreen()) {
            barOver = true;
            return true;
          }
          return false;
        }
        // Instagram has no bar in the messages list. Unhooked adds one.
        if (path.indexOf('/direct/') === 0) {
          // Out of a chat: the chat is still on screen for a moment. The bar comes when the list does.
          if (justMoved && isChat(cameFrom) && chatOnScreen()) { return false; }
          return true;
        }
        // Everywhere else: where Instagram has its own.
        if (barEl && barEl.isConnected) { hadBar = true; return true; }
        // The feed, search and your own profile always have one. No need to wait for Instagram to draw it.
        if (hadBar && (path === home || path.indexOf('/explore') === 0 || (profilePath && path.indexOf(profilePath) === 0))) { return true; }
        // Between two pages Instagram's bar is gone for a moment. Ours stays up meanwhile,
        // so it does not blink on the way from the messages list to the feed.
        return hadBar && Date.now() - movedAt < 2500;
      }
      function reportBar() {
        if (!ownBar) { return; }
        var path = location.pathname;
        var show = wantsBar(path);
        var tab = path.indexOf('/direct/') === 0 ? 'messages' : path === home ? 'home' : path.indexOf('/explore') === 0 ? 'search' :
          (profilePath && path.indexOf(profilePath) === 0) ? 'profile' : '';
        if (rules.glassBar) document.documentElement.style.setProperty('--unhooked-bar-room', show ? glassRoom + 'px' : '0px');
        var state = JSON.stringify({ type: 'bar', show: show, over: barOver, tab: tab, profile: profilePath, avatar: avatar, unread: unreadMessages() });
        if (state !== lastBar) {
          lastBar = state;
          tellApp(JSON.parse(state));
        }
      }
      var ownMove = false;
      if (ownBar) {
        window.__unhookedGo = function (tab) {
          var path = { home: home, search: '/explore/', messages: '/direct/inbox/', profile: profilePath }[tab];
          if (!path) { return; }
          // Tapping the button of the page you are on goes back to its top.
          if (location.pathname === path) {
            try { window.scrollTo({ top: 0, behavior: 'smooth' }); } catch (e) { window.scrollTo(0, 0); }
            return;
          }
          // Instagram's own link, where its (hidden) bar is on the page: the move it would make itself.
          var link = barEl && barEl.isConnected ? barEl.querySelector('a[href="' + path + '"]') : null;
          if (link) { link.click(); return; }
          // No bar on this page (the messages list): change the address and tell Instagram it changed.
          // It then draws the new page without loading everything again.
          try {
            hadBar = true;
            history.pushState(null, '', path);
            ownMove = true;
            window.dispatchEvent(new PopStateEvent('popstate', { state: null }));
          } catch (e) {
            location.href = path;
          } finally {
            ownMove = false;
          }
        };
      }

      // The little reaction under a message (see the CSS for [data-unhooked-react]): the pill itself, the
      // row that pulls it up into the bubble, and the row under that, which gets the room below it.
      // Found by shape: a reaction button holding a small pill with only emoji (and maybe a count) in it.
      function markReactions() {
        if (!/^\/direct\/t\//.test(location.pathname)) { return; }
        var buttons = document.querySelectorAll('div[role="button"] > div[role="none"]:not([data-unhooked-react])');
        for (var i = 0; i < buttons.length; i++) {
          var pill = buttons[i];
          var words = (pill.textContent || '').trim();
          if (!words || words.length > 12 || /[A-Za-z]/.test(words)) { continue; }
          var box = pill.getBoundingClientRect();
          if (box.height < 12 || box.height > 30 || box.width > 120) { continue; }
          if (!pill.querySelector('span')) { continue; }
          var button = pill.parentElement;
          var shift = button && button.parentElement;
          var room = shift && shift.parentElement;
          if (!shift || !room || getComputedStyle(shift).transform === 'none') { continue; }
          pill.setAttribute('data-unhooked-react', '');
          shift.setAttribute('data-unhooked-react-shift', '');
          room.setAttribute('data-unhooked-react-room', '');
        }
      }

      // ---------------------------------------------------------------- Reels and posts sent in chats
      // The website draws a shared Reel as a 200 by 356 card with nothing beside it. The app draws it
      // smaller, with a play button and a round share button next to it. The card's boxes are tagged
      // here and sized by the style above. Share works Instagram's own "Forward" (under "See more
      // options" for that message), so it opens Instagram's own share sheet. A save button as in the app
      // is left out: the website offers no way to save a post from a chat.
      var shareIcon = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"><path d="M22 3 9.2 10.1M22 3l-6.8 18-3.9-8.5L2.5 6.6Z"/></svg>';
      function markShareCards() {
        if (!isChat(location.pathname)) return;
        var clips = document.querySelectorAll('[role="group"] [role="article"] svg[aria-label="Clip"]');
        for (var i = 0; i < clips.length; i++) {
          var article = clips[i].closest('[role="article"]');
          if (!article || (article.querySelector('[data-unhooked-sc-frame]') && article.querySelector('[data-unhooked-sc-share]'))) continue;
          var media = null, imgs = article.getElementsByTagName('img');
          for (var k = 0; k < imgs.length; k++) { var r = imgs[k].getBoundingClientRect(); if (r.width >= 120 && r.height >= 200) { media = imgs[k]; break; } }
          if (!media) { var v = article.querySelector('video'); if (v && v.getBoundingClientRect().height >= 200) media = v; }
          if (!media) continue;
          var size = media.getBoundingClientRect();
          // Every box from the picture up to the message that is as big as the card gets the card's size.
          for (var el = media; el; el = el.parentElement) {
            var b = el.getBoundingClientRect();
            if (Math.abs(b.width - size.width) > 2 || Math.abs(b.height - size.height) > 2) break;
            el.setAttribute('data-unhooked-sc', '');
            if (!article.querySelector('[data-unhooked-sc-frame]') && getComputedStyle(el).overflow === 'hidden' && parseFloat(getComputedStyle(el).borderTopLeftRadius) > 8) el.setAttribute('data-unhooked-sc-frame', '');
            if (el === article) break;
          }
          // The sender's picture in the card's header, and the boxes around it of the same size.
          for (var a = 0; a < imgs.length; a++) {
            var ar = imgs[a].getBoundingClientRect();
            if (imgs[a] === media || ar.width < 20 || ar.width > 48 || Math.abs(ar.width - ar.height) > 2) continue;
            for (var p = imgs[a]; p && p !== article; p = p.parentElement) {
              var pr = p.getBoundingClientRect();
              if (Math.abs(pr.width - ar.width) > 2 || Math.abs(pr.height - ar.height) > 2) break;
              p.setAttribute('data-unhooked-sc-av', '');
            }
            break;
          }
          article.setAttribute('data-unhooked-sc-art', '');
          var row = article.parentElement;
          var mine = row && (article.getBoundingClientRect().left + article.getBoundingClientRect().width / 2) > row.getBoundingClientRect().left + row.getBoundingClientRect().width / 2;
          var share = document.createElement('div');
          share.setAttribute('data-unhooked-sc-share', mine ? 'left' : 'right');
          share.setAttribute('role', 'button');
          share.setAttribute('aria-label', 'Share');
          share.innerHTML = shareIcon;
          share.addEventListener('click', forwardMessage, true);
          if (!article.querySelector('[data-unhooked-sc-share]')) article.appendChild(share);
        }
        // Two Reels sent one after the other sit 3 points apart, as in the app (the website leaves 10:
        // 4 above and below each card's row and 2 between the blocks). The row of the second card moves
        // up 7 points. Only when nothing sits between the two cards.
        var arts = document.querySelectorAll('[data-unhooked-sc-art]');
        for (var t = 0; t < arts.length; t++) {
          var cardRow = arts[t].parentElement && arts[t].parentElement.parentElement;
          if (!cardRow) continue;
          var above = t > 0 ? arts[t - 1].getBoundingClientRect() : null;
          var space = above ? arts[t].getBoundingClientRect().top - above.bottom : -1;
          var tight = space >= 0 && space <= 12;
          if (tight !== cardRow.hasAttribute('data-unhooked-sc-tight')) {
            if (tight) cardRow.setAttribute('data-unhooked-sc-tight', ''); else cardRow.removeAttribute('data-unhooked-sc-tight');
          }
        }
      }
      function forwardMessage(event) {
        event.preventDefault();
        event.stopPropagation();
        var article = event.currentTarget.closest('[role="article"]');
        var row = article && article.parentElement;
        var more = row && row.querySelector('svg[aria-label^="See more options"]');
        if (!more) return;
        tellApp({ type: 'haptic', kind: 'send' });
        (more.closest('[role="button"]') || more.parentElement).click();
        // The menu opens a moment later; it is kept out of sight and its "Forward" pressed.
        var tries = 0;
        (function look() {
          var items = document.querySelectorAll('[role="dialog"] [role="button"], [role="dialog"] [role="menuitem"]');
          for (var i = 0; i < items.length; i++) {
            if ((items[i].textContent || '').trim().indexOf('Forward') !== 0) continue;
            var menu = items[i].closest('[role="dialog"]');
            if (menu) menu.style.setProperty('visibility', 'hidden', 'important');
            items[i].click();
            return;
          }
          if (tries++ < 30) setTimeout(look, 50);
        })();
      }

      function tick() {
        if (!document.body) { return; }
        markPage();
        markReactions();
        markComposer();
        markHeader();
        markShareCards();
        tagBar();
        reportBar();
        tagGear();
        sweepBanners();
        placeCall();
        reportColors();
        syncBarWithTyping();
        if (inChats()) { handleReelViewers(); }
      }
      // A few times a second is plenty for all of the above. tickSoon() is for right after a page change.
      setInterval(tick, 600);
      var pendingTick = null;
      function tickSoon() {
        if (pendingTick) return;
        pendingTick = setTimeout(function () { pendingTick = null; tick(); }, 120);
      }
      // startWatching performs the initial tick when the body is available.
      if (typeof MutationObserver === 'undefined') document.addEventListener('DOMContentLoaded', tick);

      // ---------------------------------------------------------------- watch: only what was just added

      // Safety net only. Unwanted posts are normally taken out of the feed's data (see "feed data")
      // and never drawn. Should Instagram change its data so that one slips through, it is found
      // here by its label ("Suggested for you", "Ad") and hidden. Each post is looked at once,
      // a moment after it appears, so that scrolling is never held up by this.
      var domHidden = 0;
      function checkArticle(article) {
        if (!article || !article.isConnected || article.hasAttribute('data-unhooked-hidden')) { return; }
        var spans = article.querySelectorAll('span');
        for (var i = 0; i < spans.length; i++) {
          if (spans[i].childElementCount) { continue; }
          if (articleTexts.indexOf((spans[i].textContent || '').trim()) !== -1) {
            article.setAttribute('data-unhooked-hidden', '1');
            domHidden += 1;
            return;
          }
        }
      }
      var waiting = [];
      function checkLater(article) {
        if (article.__unhookedSeen) { return; }
        article.__unhookedSeen = true;
        if (!waiting.length) {
          setTimeout(function () {
            var batch = waiting;
            waiting = [];
            for (var i = 0; i < batch.length; i++) { checkArticle(batch[i]); }
          }, 300);
        }
        waiting.push(article);
      }
      function watch(records) {
        // A reaction just added to a message gets its app look before the page is drawn (on the next tick
        // it would first show the website's own and then jump).
        markReactions();
        if (sigList && (!sigList.isConnected || !sigStrip.isConnected)) {
          watchList(null, null);
          tellApp({ type: 'typingSig', sig: '' });
        }
        if (live && (!live.list.isConnected || !live.strip.isConnected)) {
          clearLive();
          tellApp({ type: 'liveListLost' });
        }
        var articles = null;
        var sawVideo = false;
        var needsBar = ownBar && !(barEl && barEl.isConnected);
        var barChanged = needsBar && !!barEl;
        var barLinks = "a[href='/direct/inbox/'],a[href='/explore/']";
        var chats = inChats();
        // Before the chat is first drawn (an observer runs before the screen is), so the box never jumps.
        if (!composerStyled() || (camera && !camera.isConnected)) markComposer();
        if (!(headerBack && headerBack.isConnected)) markHeader();
        if (chats) markShareCards();
        if (callOn && !(callEl && callEl.isConnected) && isChat(location.pathname)) placeCall();
        for (var r = 0; r < records.length; r++) {
          var added = records[r].addedNodes;
          for (var n = 0; n < added.length; n++) {
            var node = added[n];
            if (node.nodeType === 1 || node.nodeType === 3) bannersDirty = true;
            if (node.nodeType !== 1) { continue; }
            if (needsBar && !barChanged && (node.matches(barLinks) ||
                (node.firstElementChild && node.querySelector(barLinks)))) barChanged = true;
            if (articleTexts.length) {
              if (node.tagName === 'ARTICLE') {
                (articles || (articles = [])).push(node);
              } else if (node.firstElementChild) {
                var inside = node.getElementsByTagName('article');
                for (var k = 0; k < inside.length; k++) { (articles || (articles = [])).push(inside[k]); }
              }
            }
            if (chats && !sawVideo && (node.tagName === 'VIDEO' || (node.firstElementChild && node.getElementsByTagName('video').length))) {
              sawVideo = true;
            }
          }
        }
        if (articles) {
          for (var a = 0; a < articles.length; a++) { checkLater(articles[a]); }
        }
        // Instagram's bar is hidden in the same moment it appears, so it never shows next to ours.
        if (barChanged) { tagBar(); reportBar(); }
        if (sawVideo) { handleReelViewers(); }
      }
      function startWatching() {
        if (!document.body || typeof MutationObserver === 'undefined') { return; }
        if (articleTexts.length) {
          var present = document.getElementsByTagName('article');
          for (var i = 0; i < present.length; i++) { checkLater(present[i]); }
        }
        new MutationObserver(watch).observe(document.body, { childList: true, subtree: true });
        tick();
        bannerBurst();
      }
      if (document.body) { startWatching(); } else { document.addEventListener('DOMContentLoaded', startWatching); }

      // ---------------------------------------------------------------- the Reel viewer in chats

      // The viewer that opens when you tap a Reel in a chat is an endless swipe feed.
      // "one": lock it to the Reel that was opened. "block": close it again. "free": leave it.
      // It does not add a step to the page history, so "back" would leave the whole chat.
      // We add one step ourselves when it opens. Going back then just closes the viewer.
      var viewer = null;
      var viewerEntry = false;
      var overlayPush = false;
      var skipPop = false;
      // The Reel viewer and the keyboard. The app makes the page shorter while the keyboard is up, and the
      // viewer then shrank the Reel to fit (a narrow box on the left on W's phone). Instead the Reel keeps
      // the height it had and runs on under the keyboard, dimmed, and only the reply pill rides up.
      var viewerTallest = 0, viewerHeight = 0;
      function fitViewer() {
        var root = document.documentElement;
        var scroller = document.querySelector('[data-unhooked-viewer]');
        if (!scroller) {
          if (viewerTallest) setTimeout(function () { noteBox('after viewer'); }, 900);
          viewerTallest = 0;
          root.removeAttribute('data-unhooked-viewer-kb');
          return;
        }
        if (innerHeight >= viewerTallest - 1) {
          viewerTallest = innerHeight;
          root.removeAttribute('data-unhooked-viewer-kb');
          var size = scroller.getBoundingClientRect();
          viewerHeight = size.height;
          root.style.setProperty('--unhooked-viewer-w', size.width + 'px');
          // Each Reel in the viewer takes its width from the page's height (9 by 16). With the keyboard
          // up the page is shorter, so they became narrow boxes. They keep the size they have now.
          var boxes = scroller.querySelectorAll('div, video, img');
          for (var b = 0; b < boxes.length && b < 600; b++) {
            var br = boxes[b].getBoundingClientRect();
            if (Math.abs(br.width - size.width) < 2 && Math.abs(br.height - size.height) < 2) boxes[b].setAttribute('data-unhooked-vfix', '');
          }
          markViewerBar(scroller);
          return;
        }
        if (innerHeight > viewerTallest - 120 || !viewerHeight) return;
        root.style.setProperty('--unhooked-viewer-h', viewerHeight + 'px');
        root.style.setProperty('--unhooked-viewer-shrink', (viewerTallest - innerHeight) + 'px');
        root.setAttribute('data-unhooked-viewer-kb', '');
      }
      // Debug builds: where the message box stands, for the phone log (box too high after a Reel, 20 Dec).
      function noteBox(when) {
        var rows = document.querySelectorAll('[data-unhooked-composer]');
        var pill = document.querySelector('[data-unhooked-pill]');
        var p = pill ? pill.getBoundingClientRect() : null;
        tellApp({ type: 'perfNote', text: when + ': marked rows ' + rows.length + ', pad ' + (rows[0] ? getComputedStyle(rows[0]).paddingBottom : '-') +
          ', box bottom ' + (p ? Math.round(innerHeight - p.bottom) : '-') + ' above the page end, page ' + innerHeight + ', typing ' + !!document.querySelector('[data-unhooked-composer-typing]') });
      }
      function markViewerBar(scroller) {
        var layer = scroller.parentElement;
        for (var up = 0; layer && up < 4 && !layer.querySelector('textarea'); up++) layer = layer.parentElement;
        var field = layer && layer.querySelector('textarea');
        if (!field) return;
        for (var el = field.parentElement; el && el !== layer; el = el.parentElement) {
          var cs = getComputedStyle(el);
          if (cs.backgroundColor === 'rgba(0, 0, 0, 0)' || parseFloat(cs.borderTopLeftRadius) < 14) continue;
          if (el.hasAttribute('data-unhooked-viewer-bar')) return;
          // Moved in from what Instagram gives it, once: 5 more points at each side, 19 more below.
          // Read first: the style is live, and the marked bar's own rule changes these at once.
          var ml = parseFloat(cs.marginLeft) || 0, mr = parseFloat(cs.marginRight) || 0, mb = parseFloat(cs.marginBottom) || 0;
          el.setAttribute('data-unhooked-viewer-bar', '');
          var wide = el.getBoundingClientRect().width;
          el.style.setProperty('width', (wide - 10) + 'px', 'important');
          el.style.setProperty('max-width', (wide - 10) + 'px', 'important');
          el.style.setProperty('margin-left', (ml + 5) + 'px', 'important');
          el.style.setProperty('margin-right', (mr + 5) + 'px', 'important');
          el.style.setProperty('--unhooked-bar-mb', mb + 'px');
          return;
        }
      }
      window.addEventListener('resize', fitViewer);
      function handleReelViewers() {
        fitViewer();
        if (!document.querySelector('[data-unhooked-viewer]')) document.documentElement.removeAttribute('data-unhooked-viewer-open');
        if (viewer && !document.contains(viewer)) {
          // Closed with its own X button: take our extra step out of the history again.
          viewer = null;
          document.documentElement.removeAttribute('data-unhooked-viewer-open');
          if (viewerEntry) { viewerEntry = false; skipPop = true; history.back(); }
        }
        var videos = document.getElementsByTagName('video');
        for (var i = 0; i < videos.length; i++) {
          if (videos[i].hasAttribute('data-unhooked-seen')) { continue; }
          videos[i].setAttribute('data-unhooked-seen', '1');
          var el = videos[i].parentElement;
          var levels = 0;
          while (el && el !== document.body && levels++ < 16) {
            if (el.hasAttribute('data-unhooked-viewer')) { break; }
            var style = getComputedStyle(el);
            if (style.scrollSnapType.indexOf('y') === 0 && (style.overflowY === 'scroll' || style.overflowY === 'auto')) {
              el.setAttribute('data-unhooked-viewer', '1');
              document.documentElement.setAttribute('data-unhooked-viewer-open', '');
              if (dmReels !== 'free') {
                el.setAttribute('data-unhooked-lock', '1');
                el.style.setProperty('overflow-y', 'hidden', 'important');
              }
              if (dmReels === 'block') {
                closeViewer(el);
              } else {
                viewer = el;
                if (!viewerEntry) {
                  viewerEntry = true;
                  overlayPush = true;
                  history.pushState(history.state, '', location.href);
                }
              }
              break;
            }
            el = el.parentElement;
          }
        }
      }
      function closeViewer(inside) {
        // "overlay" is the viewer's own layer: the nearest layer above the Reel that is laid over the page.
        // Hiding anything further out would blank the whole chat behind it.
        var overlay = null;
        var el = inside;
        while (el && el !== document.body) {
          var position = getComputedStyle(el).position;
          if (!overlay && (position === 'absolute' || position === 'fixed')) { overlay = el; }
          var close = el.querySelector("svg[aria-label='Close']");
          if (close || position === 'fixed') {
            var button = close && (close.closest("[role='button'], button") || close.parentElement);
            var layer = overlay || el;
            if (button) {
              // Hide the viewer at once, so its own closing animation is never seen, then let Instagram close it.
              layer.style.setProperty('visibility', 'hidden', 'important');
              setTimeout(function () {
                if (document.contains(layer)) { layer.style.removeProperty('visibility'); }
              }, 700);
              button.click();
            } else {
              layer.style.setProperty('display', 'none', 'important');
            }
            return;
          }
          el = el.parentElement;
        }
      }
      // In "block" mode a tap on a shared Reel in a chat does nothing.
      function isSharedReel(target) {
        if (!inChats()) { return false; }
        var el = target.closest("[role='button']");
        var levels = 0;
        while (el && levels++ < 3) {
          if (el.querySelector && el.querySelector("svg[aria-label='Clip']")) {
            var rect = el.getBoundingClientRect();
            return rect.width < 320 && rect.height < 520;
          }
          el = el.parentElement ? el.parentElement.closest("[role='button']") : null;
        }
        return false;
      }

      // ---------------------------------------------------------------- pull down to reload

      // Pulling the page down and letting go reloads it. Where the whole page can slide, the app
      // watches the slide itself and asks one thing of this script: is a pull allowed where the
      // finger went down? It is not allowed inside a chat or a story, or on anything laid over the
      // page (a photo, a sheet), because there a swipe down means "close this".
      // Some pages cannot slide at all (the messages list). There the pull is measured here, from
      // the finger, and the app shows it.
      function pullAllowed(target) {
        var path = location.pathname;
        if (/^\/(direct\/t|stories)\//.test(path)) { return false; }
        if (!target || !target.closest) { return true; }
        if (target.closest("[role='dialog']")) { return false; }
        // The messages list is not looked into any further.
        if (path.indexOf('/direct/') === 0) { return true; }
        var el = target;
        var levels = 0;
        while (el && el !== document.body && el !== document.documentElement && levels++ < 40) {
          if (getComputedStyle(el).position === 'fixed') {
            var rect = el.getBoundingClientRect();
            if (rect.width >= innerWidth * 0.9 && rect.height >= innerHeight * 0.8) { return false; }
          }
          el = el.parentElement;
        }
        return true;
      }
      function pageSlides() {
        var root = document.scrollingElement || document.documentElement;
        return !!root && root.scrollHeight > innerHeight + 1;
      }
      function scrollerOf(target) {
        var el = target;
        var levels = 0;
        while (el && el !== document.body && el !== document.documentElement && levels++ < 40) {
          if (el.scrollHeight > el.clientHeight + 1) {
            var overflow = getComputedStyle(el).overflowY;
            if (overflow === 'auto' || overflow === 'scroll') { return el; }
          }
          el = el.parentElement;
        }
        return null;
      }
      var nextFrame = typeof requestAnimationFrame === 'function' ? requestAnimationFrame : function (f) { setTimeout(f, 16); };
      var pull = null;
      function endPull(letGo) {
        if (pull && pull.active) { tellApp({ type: 'pullEnd', distance: letGo ? pull.distance : 0 }); }
        pull = null;
      }
      document.addEventListener('touchstart', function (event) {
        pull = null;
        var touch = event.touches && event.touches.length === 1 ? event.touches[0] : null;
        // Scrolled down the page: no pull can start here, and nothing more needs working out.
        if (!touch || window.scrollY > 0) {
          tellApp({ type: 'pullState', allowed: false });
          return;
        }
        var allowed = pullAllowed(event.target);
        tellApp({ type: 'pullState', allowed: allowed });
        if (!allowed) { return; }
        // A page that slides under the finger is handled by the app. What is measured here is the
        // rest: a page that cannot slide, or a list inside the page that scrolls by itself.
        var scroller = scrollerOf(event.target);
        if (!scroller && pageSlides()) { return; }
        if (scroller && scroller.scrollTop > 0) { return; }
        pull = { x: touch.clientX, y: touch.clientY, scroller: scroller, active: false, distance: 0, queued: false };
      }, { passive: true, capture: true });
      document.addEventListener('touchmove', function (event) {
        if (!pull) { return; }
        var touch = event.touches && event.touches.length === 1 ? event.touches[0] : null;
        if (!touch) { endPull(false); return; }
        var dx = touch.clientX - pull.x;
        var dy = touch.clientY - pull.y;
        if (!pull.active) {
          // Upwards or sideways: not a pull.
          if (dy < -6 || Math.abs(dx) > Math.max(12, dy)) { pull = null; return; }
          if (dy < 14) { return; }
          pull.active = true;
        }
        if (pull.scroller && pull.scroller.scrollTop > 0) { endPull(false); return; }
        pull.distance = Math.max(0, dy);
        if (!pull.queued) {
          pull.queued = true;
          var current = pull;
          nextFrame(function () {
            current.queued = false;
            if (pull === current) { tellApp({ type: 'pull', distance: current.distance }); }
          });
        }
      }, { passive: true, capture: true });
      document.addEventListener('touchend', function () { endPull(true); }, { passive: true, capture: true });

      // ---------------------------------------------------------------- haptics: a tap in the hand
      // Instagram's site is silent in the hand. The app can tap, but only the page knows what was pressed.
      // A like, an unlike, a save and a sent message are told to the app, which does the tapping.
      function smallButton(target) {
        var button = target && target.closest ? target.closest("[role='button'], button") : null;
        if (!button || !button.getBoundingClientRect) { return null; }
        var box = button.getBoundingClientRect();
        return box.width <= 90 && box.height <= 90 ? button : null;
      }
      function labelOfButton(button) {
        var own = button.getAttribute('aria-label');
        if (own) { return own; }
        var icon = button.querySelector('svg[aria-label]');
        if (icon) { return icon.getAttribute('aria-label') || ''; }
        return (button.textContent || '').trim().slice(0, 20);
      }
      // The heart, painted by Unhooked the moment the finger lifts. Instagram's own heart can take a
      // moment to change. Ours lies on top until Instagram's has caught up, then goes away.
      // Should Instagram not follow (the like failed), ours goes after a few seconds and the truth shows.
      var HEART = 'M12 21s-7.5-4.6-10-9.1C.4 8.9 1.9 5 5.6 4.3c2-.4 3.9.5 5 2 .5.6.9 1.2 1.4 1.2s.9-.6 1.4-1.2c1.1-1.5 3-2.4 5-2 3.7.7 5.2 4.6 3.6 7.6C19.5 16.4 12 21 12 21z';
      function paintHeart(button, liked) {
        var icon = button.querySelector ? button.querySelector('svg[aria-label]') : null;
        if (!icon || !document.body || !document.createElement) { return; }
        var box = icon.getBoundingClientRect();
        if (!box.width) { return; }
        var ours = document.createElement('div');
        ours.setAttribute('data-unhooked-heart', '1');
        ours.style.cssText = 'position:absolute;pointer-events:none;z-index:6;left:' + (box.left + window.scrollX) + 'px;top:' +
          (box.top + window.scrollY) + 'px;width:' + box.width + 'px;height:' + box.height + 'px;color:' + getComputedStyle(icon).color +
          ';transition:transform 0.16s ease-out;transform:scale(' + (liked ? '0.7' : '1') + ');';
        ours.innerHTML = '<svg viewBox="0 0 24 24" width="100%" height="100%"><path d="' + HEART + '" ' +
          (liked ? 'fill="#ff3040"' : 'fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"') + '/></svg>';
        document.body.appendChild(ours);
        icon.style.visibility = 'hidden';
        nextFrame(function () { ours.style.transform = 'scale(' + (liked ? '1.12' : '1') + ')'; setTimeout(function () { ours.style.transform = 'scale(1)'; }, 170); });
        var want = liked ? 'Unlike' : 'Like';
        var tries = 0;
        var timer = setInterval(function () {
          tries++;
          var now = button.isConnected ? button.querySelector('svg[aria-label]') : null;
          var caughtUp = !now || now.getAttribute('aria-label') === want;
          if (caughtUp || tries > 60) {
            clearInterval(timer);
            if (ours.parentNode) { ours.parentNode.removeChild(ours); }
            if (icon.style) { icon.style.visibility = ''; }
            if (now && now.style) { now.style.visibility = ''; }
          }
        }, 50);
      }

      // What a small button means, and the tap in the hand for it.
      function tapOn(button, paint) {
        var label = labelOfButton(button);
        if (label === 'Like') { tellApp({ type: 'haptic', kind: 'like' }); if (paint) { paintHeart(button, true); } return true; }
        if (label === 'Unlike') { tellApp({ type: 'haptic', kind: 'unlike' }); if (paint) { paintHeart(button, false); } return true; }
        if (label === 'Save' || label === 'Remove') { tellApp({ type: 'haptic', kind: 'save' }); return true; }
        if (label === 'Send' && /^\/direct\//.test(location.pathname)) { tellApp({ type: 'haptic', kind: 'send' }); return true; }
        return false;
      }
      // The finger lifting is the moment that counts: the tap in the hand and the heart come then,
      // not when Instagram's page gets round to it. The "click" that follows is then left alone.
      var tappedAt = 0;
      var pressed = null;
      document.addEventListener('touchstart', function (event) {
        var touch = event.touches && event.touches.length === 1 ? event.touches[0] : null;
        var button = touch ? smallButton(event.target) : null;
        pressed = button ? { button: button, x: touch.clientX, y: touch.clientY, time: Date.now() } : null;
      }, { passive: true, capture: true });
      document.addEventListener('touchend', function (event) {
        var down = pressed;
        pressed = null;
        var touch = event.changedTouches && event.changedTouches[0];
        if (!down || !touch) { return; }
        if (Date.now() - down.time > 600 || Math.abs(touch.clientX - down.x) > 10 || Math.abs(touch.clientY - down.y) > 10) { return; }
        if (tapOn(down.button, true)) { tappedAt = Date.now(); }
      }, { passive: true, capture: true });
      document.addEventListener('click', function (event) {
        if (Date.now() - tappedAt < 700) { return; }
        var button = smallButton(event.target);
        if (button) { tapOn(button, false); }
      }, { passive: true, capture: true });

      // A double tap on a photo. Whether it liked the post is Instagram's business, so the tap in the hand
      // waits until the heart under the post has really changed from "Like" to "Unlike".
      var lastTap = null;
      var tapStart = null;
      document.addEventListener('touchstart', function (event) {
        var touch = event.touches && event.touches.length === 1 ? event.touches[0] : null;
        tapStart = touch ? { x: touch.clientX, y: touch.clientY, time: Date.now(), target: event.target } : null;
      }, { passive: true, capture: true });
      document.addEventListener('touchend', function (event) {
        var start = tapStart;
        tapStart = null;
        var touch = event.changedTouches && event.changedTouches[0];
        if (!start || !touch) { return; }
        var now = Date.now();
        // A tap, not a drag or a long press.
        if (now - start.time > 350 || Math.abs(touch.clientX - start.x) > 12 || Math.abs(touch.clientY - start.y) > 12) { lastTap = null; return; }
        var previous = lastTap;
        lastTap = { x: touch.clientX, y: touch.clientY, time: now };
        if (!previous || now - previous.time > 350 || Math.abs(previous.x - touch.clientX) > 40 || Math.abs(previous.y - touch.clientY) > 40) { return; }
        lastTap = null;
        var post = start.target && start.target.closest ? start.target.closest('article') : null;
        if (!post || smallButton(start.target)) { return; }
        if (!post.querySelector("svg[aria-label='Like']")) { return; }   // Already liked, or no heart here.
        var tries = 0;
        var timer = setInterval(function () {
          tries++;
          if (post.querySelector("svg[aria-label='Unlike']")) {
            clearInterval(timer);
            tellApp({ type: 'haptic', kind: 'like' });
          } else if (tries > 20 || !post.isConnected) {
            clearInterval(timer);
          }
        }, 40);
      }, { passive: true, capture: true });
      document.addEventListener('touchcancel', function () { endPull(false); }, { passive: true, capture: true });

      // ---------------------------------------------------------------- keyboard: swipe down to put it away
      // Let WebKit scroll the messages for the whole drag. A downward gesture closes the keyboard
      // if it starts on the composer or reaches it from above. Keep the list where the drag left it.
      var boxDrag = null;
      // The whole strip the box sits in: the box and the buttons beside it. null when nothing is being typed.
      function typingStrip() {
        var el = document.activeElement;
        if (!isTyping(el)) { return null; }
        for (var i = 0; el.parentElement && i < 8; i++) {
          if (el.getBoundingClientRect().width >= window.innerWidth * 0.8) { break; }
          el = el.parentElement;
        }
        return el;
      }
      document.addEventListener('touchstart', function (event) {
        var touch = event.touches && event.touches.length === 1 ? event.touches[0] : null;
        var strip = touch ? typingStrip() : null;
        boxDrag = null;
        settlingKeyboardScroll = null;
        // A new gesture takes precedence over a pending position from the last dismissal.
        if (keyboardScrollAnchor && keyboardScrollAnchor.direction > 0) { keyboardScrollAnchor = null; }
        if (!strip) { return; }
        var onStrip = !!(strip.contains && strip.contains(event.target));
        var top = strip.getBoundingClientRect().top;
        if (onStrip || touch.clientY < top) {
          boxDrag = { x: touch.clientX, y: touch.clientY, onStrip: onStrip, top: top, editor: document.activeElement };
        }
      }, { passive: true, capture: true });
      document.addEventListener('touchmove', function (event) {
        var d = boxDrag;
        if (!d) { return; }
        var touch = event.touches && event.touches.length === 1 ? event.touches[0] : null;
        if (!touch || document.activeElement !== d.editor) { boxDrag = null; return; }
        var dy = touch.clientY - d.y, dx = Math.abs(touch.clientX - d.x);
        if (dy <= 28 || dy <= dx * 1.5) { return; }
        // From above, the finger has to come down to the strip (a little before it is enough).
        if (!d.onStrip && touch.clientY < d.top - 14) { return; }
        boxDrag = null;
        // The native animation may reuse a snapshot. Send the actual position before it starts.
        sigCheck();
        if (d.editor.blur) d.editor.blur();
      }, { passive: true, capture: true });
      function stopBoxDrag() { boxDrag = null; }
      document.addEventListener('touchend', stopBoxDrag, { passive: true, capture: true });
      document.addEventListener('touchcancel', stopBoxDrag, { passive: true, capture: true });

      // A box is tapped to type in: tell the app where it sits. With the box at the bottom of the page
      // and a list of messages above it that stands at its end, the app lets the messages glide up
      // with the keyboard (see keyboardMoves in the app). For that the list has to stand at its end
      // again once the page is shorter, so that is seen to here (keepAtEnd).
      // A reverse flex list needs extra scroll room above its oldest message.
      // Keep React's children untouched. Cancel only animations we created.
      var live = null;
      // A wide editor may already pass typingStrip's width test. Move its
      // surrounding controls too, without pulling the list or header along.
      function composerRow(strip, list) {
        var bottom = list.getBoundingClientRect().bottom;
        for (var i = 0; i < 6; i++) {
          var parent = strip.parentElement;
          if (!parent || parent === document.body || parent.contains(list)) break;
          var rect = parent.getBoundingClientRect();
          if (!rect.height || rect.top < bottom - 4 || rect.height > innerHeight / 3) break;
          strip = parent;
        }
        return strip;
      }
      // The list slides up over whatever lies above it, so its top has to be cut off. Cutting it
      // inside the animation (clip-path) keeps the whole animation on the page's own thread, which is
      // at its busiest right after a tap on the box. Where a box around the list begins exactly where
      // the list does, that box does the cutting, standing still, and the animation is movement only.
      function clipHost(list) {
        var top = list.getBoundingClientRect().top;
        for (var el = list.parentElement, i = 0; el && el !== document.body && i < 4; el = el.parentElement, i++) {
          var rect = el.getBoundingClientRect();
          // A parent without a box of its own (display: contents) is looked through.
          if (!rect.height) continue;
          return Math.abs(rect.top - top) <= 1 ? el : null;
        }
        return null;
      }
      function clearLive() {
        liftComposer(true);
        if (!live) return;
        live.animations.forEach(function (a) { a.cancel(); });
        if (live.host) live.host.removeAttribute('data-unhooked-live-clip');
        live.list.removeAttribute('data-unhooked-live');
        live.list.style.removeProperty('--unhooked-room');
        live = null;
      }
      if (rules.liveKeyboard) {
        window.__unhookedLiveKeyboard = function (inset, duration) {
          if (!live) return false;
          var state = live, list = state.list, strip = state.strip;
          if (!list.isConnected || !strip.isConnected || state.path !== location.pathname ||
              (inset && (list.clientHeight < inset + 80 || !strip.contains(document.activeElement)))) {
            clearLive();
            return false;
          }
          var from = state.inset;
          // The room below the box is only for a keyboard that is down. The app's slide allows for it.
          liftComposer(!inset);
          var host = state.host && state.host.isConnected ? state.host : null;
          if (host) host.setAttribute('data-unhooked-live-clip', '');
          state.animations.forEach(function (a) { a.cancel(); });
          state.animations = [];
          state.inset = inset;
          if (inset) {
            list.style.setProperty('--unhooked-room', inset + 'px');
            list.setAttribute('data-unhooked-live', '');
          }
          var options = {duration: duration, easing: 'cubic-bezier(.2,.8,.25,1)', fill: 'both'};
          function frame(y, clip) {
            var f = {translate: '0 ' + (-y) + 'px'};
            if (clip) f.clipPath = 'inset(' + y + 'px 0 0)';
            return f;
          }
          try {
            state.animations.push(list.animate([frame(from,!host),frame(inset,!host)], options));
            state.animations.push(strip.animate([frame(from,false),frame(inset,false)], options));
            if (!inset) state.animations[0].onfinish = function () {
              if (live === state && !state.inset) clearLive();
            };
            return host ? 'moved' : 'clipped';
          } catch (e) { clearLive(); return false; }
        };
        window.addEventListener('pagehide', clearLive);
      }
      var endList = null;
      function listAbove(strip) {
        if (!document.elementFromPoint) { return null; }
        var top = strip.getBoundingClientRect().top;
        var el = document.elementFromPoint(Math.floor(window.innerWidth / 2), Math.floor(top - 24));
        for (var i = 0; el && el !== document.body && i < 30; i++) {
          var style = getComputedStyle(el);
          if ((style.overflowY === 'auto' || style.overflowY === 'scroll') && el.scrollHeight > el.clientHeight + 1) { return el; }
          el = el.parentElement;
        }
        return null;
      }
      // A list that is filled from the bottom up counts its place from the bottom.
      function upsideDown(list) { return getComputedStyle(list).flexDirection === 'column-reverse'; }
      function distanceFromEnd(list, reversed) {
        return Math.max(0, reversed ? -list.scrollTop : list.scrollHeight - list.clientHeight - list.scrollTop);
      }
      function keepAtEnd() {
        if (!endList || !endList.isConnected) { return; }
        endList.scrollTop = endList.scrollHeight;
      }
      // While a box is typed in, the app keeps a picture of the chat as it stood before the keyboard
      // came up, and shows it again when the keyboard goes. The picture is only right while the chat
      // has not changed, so the page says when it has: how long the list is, how tall the strip is.
      var sigList = null, sigStrip = null, sigLast = '', sigDue = false, sigWatch = null;
      var sigResize = null;
      var keyboardScrollAnchor = null;
      var settlingKeyboardScroll = null;
      function keepKeyboardScroll(list, reversed, direction, distance) {
        keyboardScrollAnchor = { list: list, reversed: reversed, direction: direction, distance: distance,
                                 height: window.innerHeight, path: location.pathname };
      }
      function restoreKeyboardScroll(anchor) {
        var list = anchor.list;
        var max = Math.max(0, list.scrollHeight - list.clientHeight);
        var distance = Math.min(max, anchor.distance);
        var target = anchor.reversed ? -distance : max - distance;
        list.scrollTop = target;
        if (!window.requestAnimationFrame) return;
        // A pending native pan can still write an offset after the resize event. Settle underneath
        // the keyboard animation, and give the list back as soon as the user begins another drag.
        settlingKeyboardScroll = anchor;
        var until = Date.now() + 240;
        function settle() {
          if (settlingKeyboardScroll !== anchor || !list.isConnected || location.pathname !== anchor.path) return;
          if (Math.abs(list.scrollTop - target) > 1) { list.scrollTop = target; }
          if (Date.now() < until) { window.requestAnimationFrame(settle); }
          else { settlingKeyboardScroll = null; }
        }
        window.requestAnimationFrame(settle);
      }
      function sigNow() {
        if (!sigList || !sigList.isConnected || !sigStrip || !sigStrip.getBoundingClientRect) { return ''; }
        var left = distanceFromEnd(sigList, upsideDown(sigList));
        return sigList.scrollHeight + ':' + Math.round(sigStrip.getBoundingClientRect().height) + ':' + Math.round(left);
      }
      function sigSoon() {
        if (sigDue) { return; }
        sigDue = true;
        setTimeout(sigCheck, 50);
      }
      function sigCheck() {
        sigDue = false;
        if (!sigList) { return; }
        var now = sigNow();
        if (now !== sigLast) { sigLast = now; tellApp({ type: 'typingSig', sig: now }); }
      }
      function watchList(list, strip) {
        if (sigList && sigList.removeEventListener) { sigList.removeEventListener('scroll', sigSoon); }
        sigList = list; sigStrip = strip;
        if (sigWatch) { sigWatch.disconnect(); sigWatch = null; }
        if (sigResize) { sigResize.disconnect(); sigResize = null; }
        if (!list) { sigLast = ''; return ''; }
        sigLast = sigNow();
        if (typeof MutationObserver === 'function' && document.body) {
          sigWatch = new MutationObserver(sigSoon);
          var changes = { childList: true, subtree: true, characterData: true };
          sigWatch.observe(list, changes);
          sigWatch.observe(strip, changes);
        }
        if (typeof ResizeObserver === 'function') {
          sigResize = new ResizeObserver(sigSoon);
          sigResize.observe(strip);
          sigResize.observe(list);
        }
        if (list.addEventListener) { list.addEventListener('scroll', sigSoon, { passive: true }); }
        return sigLast;
      }
      document.addEventListener('focusin', function (event) {
        endList = null;
        keyboardScrollAnchor = null;
        settlingKeyboardScroll = null;
        if (!isTyping(event.target)) { return; }
        var strip = typingStrip();
        if (!strip) { return; }
        var box = strip.getBoundingClientRect();
        markComposer();
        var info = { type: 'typing', stripBottom: box.bottom, height: window.innerHeight, listTop: -1, atEnd: false, sig: '', upside: false, lift: composerLift() };
        var list = box.top > 60 ? listAbove(strip) : null;
        if (list) {
          info.upside = upsideDown(list);
          var left = distanceFromEnd(list, info.upside);
          info.listTop = Math.max(0, list.getBoundingClientRect().top);
          info.atEnd = left < 4;
          if (info.upside) { keepKeyboardScroll(list, true, -1, left); }
          else if (info.atEnd) { endList = list; }
          if (rules.liveKeyboard && info.upside) {
            strip = composerRow(strip, list);
            box = strip.getBoundingClientRect();
            info.stripBottom = box.bottom;
          }
          if (rules.liveKeyboard && window.__unhookedLiveKeyboard && info.upside && isChat(location.pathname) &&
              !list.contains(strip) && !strip.contains(list) && list.animate && strip.animate &&
              box.bottom >= window.innerHeight - 70 && getComputedStyle(list).display === 'flex' &&
              strip !== event.target && getComputedStyle(strip).translate === 'none' &&
              getComputedStyle(list).translate === 'none' && getComputedStyle(list).clipPath === 'none' && getComputedStyle(list, '::after').content === 'none' &&
              !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
            if (live && (live.list !== list || live.strip !== strip)) clearLive();
            if (!live) live = {list: list, strip: strip, path: location.pathname, animations: [], inset: 0, host: clipHost(list)};
            info.live = true;
          }
          if (info.live) {
            keyboardScrollAnchor = null;
            watchList(null, null);
          } else {
            info.sig = watchList(list, strip);
          }
        }
        tellApp(info);
      }, true);
      document.addEventListener('focusout', function (event) {
        if (isTyping(event.target) && sigList && sigList.isConnected && upsideDown(sigList)) {
          keepKeyboardScroll(sigList, true, 1, distanceFromEnd(sigList, true));
        }
        endList = null;
        watchList(null, null);
      }, true);

      // The app ends the page where the keyboard begins, so the page gets shorter when the keyboard
      // comes up. A box that was in sight when it was tapped may then lie below the edge (a box in the
      // middle of a long page, not one at the bottom of a chat). It is brought back into sight.
      var heightBefore = window.innerHeight;
      var sightTimer = null;
      window.addEventListener('resize', function () {
        var shorter = window.innerHeight < heightBefore - 1;
        heightBefore = window.innerHeight;
        if (keyboardScrollAnchor && (!keyboardScrollAnchor.list.isConnected || keyboardScrollAnchor.path !== location.pathname)) {
          keyboardScrollAnchor = null;
        }
        if (keyboardScrollAnchor && (window.innerHeight - keyboardScrollAnchor.height) * keyboardScrollAnchor.direction > 100) {
          var anchor = keyboardScrollAnchor;
          keyboardScrollAnchor = null;
          // WebKit may hold the top edge in place on resize. The chat animation follows the composer.
          restoreKeyboardScroll(anchor);
        }
        if (!shorter) { return; }
        if (endList) {
          keepAtEnd();
          if (window.requestAnimationFrame) { requestAnimationFrame(function () { keepAtEnd(); requestAnimationFrame(keepAtEnd); }); }
        }
        if (sightTimer) { clearTimeout(sightTimer); }
        sightTimer = setTimeout(function () {
          sightTimer = null;
          var el = document.activeElement;
          if (!isTyping(el) || !el.getBoundingClientRect) { return; }
          var box = el.getBoundingClientRect();
          if (box.bottom > window.innerHeight || box.top < 0) {
            try { el.scrollIntoView({ block: 'nearest' }); } catch (e) {}
          }
        }, 120);
      });

      // ---------------------------------------------------------------- swipe to reply
      // In a chat, slide a message sideways to reply to it, as in Instagram's own app: a message from
      // someone else slides right, your own slides left. A round arrow grows where the message was.
      // Far enough and it "locks": the arrow changes colour and the hand gets a tap. Let go and the
      // reply starts. Slide back first and it unlocks, with a lighter tap, and nothing happens.
      //
      // The reply itself is Instagram's: every message has a "Reply" button of Instagram's own next to
      // it (it stays see-through until a mouse is over it). Letting go presses that button.
      // No such button on a message means no slide for it either.
      var REPLY = "[aria-label^='Reply to message from'], [aria-label='Reply to this message']";
      var LOCK_AT = 56;
      function replyButtonsIn(el) {
        var found = el.querySelectorAll ? el.querySelectorAll(REPLY) : [];
        var out = [];
        for (var i = 0; i < found.length; i++) {
          var b = (found[i].closest && found[i].closest("[role='button'], button")) || found[i];
          if (out.indexOf(b) < 0) { out.push(b); }
        }
        return out;
      }
      // The message under the finger: the smallest box around it that holds exactly one Reply button.
      function messageRowOf(target) {
        var el = target;
        var below = null;
        for (var i = 0; el && el !== document.body && i < 16; i++) {
          var buttons = replyButtonsIn(el);
          if (buttons.length === 1) {
            if (buttons[0].contains && buttons[0].contains(target)) { return null; }
            // What slides is everything that belongs to this one message: the bubble, the picture
            // beside it and the reactions under it. That is the biggest box around it that still
            // holds no other message (and is not much taller than the message, so that with a single
            // message in the chat it is not the whole list).
            var whole = el;
            var tall = el.getBoundingClientRect ? el.getBoundingClientRect().height : 0;
            for (var up = 0; up < 6; up++) {
              var parent = whole.parentElement;
              if (!parent || parent === document.body || !parent.getBoundingClientRect) { break; }
              var high = parent.getBoundingClientRect().height;
              // (A message that answers another has that other one quoted above it: up to 240 more.)
              if (replyButtonsIn(parent).length !== 1 || high > tall + 240 || high > window.innerHeight * 0.6) { break; }
              whole = parent;
            }
            return { row: el, button: buttons[0], mover: whole };
          }
          if (buttons.length > 1) { return null; }
          below = el;
          el = el.parentElement;
        }
        return null;
      }
      var ARROW = '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M9.5 7.5 4 12.5l5.5 5"/><path d="M4 12.5h10a6 6 0 0 1 6 6"/></svg>';
      var swipe = null;
      // Where the words of a message stand, all of them together. (The thing under the finger may
      // be a box as wide as the screen, which does not tell whose message it is.)
      function wordsBox(el) {
        try {
          if (!el || !document.createTreeWalker || !document.createRange) { return null; }
          var walker = document.createTreeWalker(el, 4, null);
          var range = document.createRange();
          var box = null, node, seen = 0;
          while ((node = walker.nextNode()) && seen < 40) {
            if (!node.nodeValue || !node.nodeValue.trim()) { continue; }
            seen++;
            range.selectNodeContents(node);
            var r = range.getBoundingClientRect();
            if (r.width < 2 || r.height < 2) { continue; }
            box = box ? { left: Math.min(box.left, r.left), right: Math.max(box.right, r.right), top: Math.min(box.top, r.top), bottom: Math.max(box.bottom, r.bottom) }
                      : { left: r.left, right: r.right, top: r.top, bottom: r.bottom };
          }
          if (!box) { return null; }
          box.height = box.bottom - box.top;
          return box;
        } catch (e) { return null; }
      }
      function swipeStart(event) {
        swipe = null;
        if (!/^\/direct\/t\//.test(location.pathname)) { return; }
        var touch = event.touches && event.touches.length === 1 ? event.touches[0] : null;
        // The left edge belongs to the swipe back.
        if (!touch || touch.clientX < 24) { return; }
        var target = event.target;
        if (!target || !target.closest || target.closest("[role='textbox'], textarea, input, [role='dialog']")) { return; }
        var found = messageRowOf(target);
        if (!found) { return; }
        var bubble = wordsBox(found.mover) || target.getBoundingClientRect();
        // Your own messages sit on the right and slide left.
        var sent = window.innerWidth - bubble.right < bubble.left;
        swipe = { x: touch.clientX, y: touch.clientY, button: found.button, mover: found.mover, dir: sent ? -1 : 1,
                  bubble: bubble, active: false, locked: false, mark: null };
      }
      function paintMark(off) {
        var s = swipe;
        if (!s || !s.mark) { return; }
        var p = Math.max(0, Math.min(1, (off - 14) / (LOCK_AT - 14)));
        var ink = getComputedStyle(document.body).color || '#888';
        var paper = getComputedStyle(document.body).backgroundColor;
        if (!paper || paper === 'transparent' || paper === 'rgba(0, 0, 0, 0)') { paper = getComputedStyle(document.documentElement).backgroundColor || '#fff'; }
        s.mark.style.opacity = s.locked ? '1' : String(0.85 * p);
        s.mark.style.transform = 'scale(' + (s.locked ? 1 : 0.55 + 0.4 * p) + ')';
        s.mark.style.background = s.locked ? ink : 'rgba(128,128,128,0.3)';
        s.mark.style.color = s.locked ? paper : ink;
      }
      function swipeMove(event) {
        var s = swipe;
        if (!s) { return; }
        var touch = event.touches && event.touches.length === 1 ? event.touches[0] : null;
        if (!touch) { swipeEnd(true); return; }
        var dx = (touch.clientX - s.x) * s.dir;
        var dy = touch.clientY - s.y;
        if (!s.active) {
          // Up or down first: that is scrolling, and this touch is left alone from here on.
          if (Math.abs(dy) > 10 && Math.abs(dy) >= Math.abs(dx)) { swipe = null; return; }
          if (dx < 10 || dx < Math.abs(dy) * 1.5) { return; }
          s.active = true;
          s.mover.style.transition = 'none';
          s.mover.style.willChange = 'transform';
          var mark = document.createElement('div');
          mark.id = 'unhooked-reply';
          var size = 32;
          var left = s.dir > 0 ? s.bubble.left + 2 : s.bubble.right - size - 2;
          mark.style.cssText = 'position:fixed;z-index:40;pointer-events:none;width:' + size + 'px;height:' + size + 'px;border-radius:50%;' +
            'display:flex;align-items:center;justify-content:center;opacity:0;transition:transform 0.12s ease-out,background 0.12s,color 0.12s;' +
            'left:' + Math.round(left) + 'px;top:' + Math.round(s.bubble.top + s.bubble.height / 2 - size / 2) + 'px;';
          mark.innerHTML = ARROW;
          document.body.appendChild(mark);
          s.mark = mark;
        }
        // The list must not scroll while a message is being slid.
        if (event.cancelable && event.preventDefault) { event.preventDefault(); }
        var pull = Math.max(0, dx - 10);
        var free = LOCK_AT + 16;
        var off = Math.min(pull <= free ? pull : free + (pull - free) * 0.2, 112);
        s.mover.style.transform = 'translateX(' + (off * s.dir) + 'px)';
        var locked = off >= LOCK_AT;
        if (locked !== s.locked) {
          s.locked = locked;
          tellApp({ type: 'haptic', kind: locked ? 'lock' : 'unlock' });
        }
        paintMark(off);
      }
      function swipeEnd(cancelled) {
        var s = swipe;
        swipe = null;
        if (!s || !s.active) { return; }
        s.mover.style.transition = 'transform 0.22s cubic-bezier(0.2, 0.8, 0.2, 1)';
        s.mover.style.transform = '';
        setTimeout(function () { s.mover.style.transition = ''; s.mover.style.willChange = ''; }, 260);
        if (s.mark) {
          s.mark.style.opacity = '0';
          setTimeout(function () { if (s.mark.parentNode) { s.mark.parentNode.removeChild(s.mark); } }, 180);
        }
        if (s.locked && !cancelled) {
          tellApp({ type: 'reply' });
          s.button.click();
          // Straight to typing, as in the app.
          var focus = function () {
            var box = document.querySelector("[role='textbox'][contenteditable='true'], textarea");
            if (box && box.focus) { box.focus(); }
          };
          focus();
          setTimeout(focus, 150);
        }
      }
      document.addEventListener('touchstart', swipeStart, { passive: true, capture: true });
      // Not passive: this one has to be able to hold the list still. It does nothing unless a message is being slid.
      document.addEventListener('touchmove', swipeMove, { passive: false, capture: true });
      document.addEventListener('touchend', function () { swipeEnd(false); }, { passive: true, capture: true });
      document.addEventListener('touchcancel', function () { swipeEnd(true); }, { passive: true, capture: true });

      // ---------------------------------------------------------------- press and hold a message (Lab)
      // The app draws the menu itself (HoldMenu.swift), like Instagram's own app: the chat blurs, the
      // message lifts, a bar of reactions sits above it and a menu below. This part answers the app's
      // questions: which message is under the finger and where exactly its bubble is, and later
      // presses Instagram's own buttons for that message (React, Reply, See more options), hidden,
      // so every reaction, reply or unsend is Instagram's. Text is read only for "Copy", when asked.
      var hold = null;
      var holdSwallow = 0;
      function radiiOf(el) {
        var s = getComputedStyle(el);
        var r = function (v) { return Math.max(0, parseFloat(v) || 0); };
        return [r(s.borderTopLeftRadius), r(s.borderTopRightRadius), r(s.borderBottomRightRadius), r(s.borderBottomLeftRadius)];
      }
      function paintedBox(el) {
        var s = getComputedStyle(el);
        var bg = s.backgroundColor;
        var painted = bg && bg !== 'transparent' && bg !== 'rgba(0, 0, 0, 0)';
        var round = Math.max.apply(null, radiiOf(el)) >= 8;
        return round && (painted || s.overflow === 'hidden' || s.overflowX === 'hidden' || el.tagName === 'IMG' || el.tagName === 'VIDEO');
      }
      // The bubble: the outermost rounded, painted box between the finger and the message row that is
      // still narrower than the chat (a photo, a shared post or a voice note is a rounded box too).
      function bubbleOf(target, row) {
        var best = null;
        for (var el = target; el && el !== row && el !== document.body; el = el.parentElement) {
          var r = el.getBoundingClientRect();
          if (r.width < 24 || r.height < 20) { continue; }
          if (r.width > innerWidth - 40 || r.height > innerHeight * 0.9) { break; }
          if (paintedBox(el)) { best = el; }
        }
        return best;
      }
      function labelledButton(row, start) {
        var svg = row.querySelector('svg[aria-label^="' + start + '"]');
        return svg ? (svg.closest("[role='button'], button") || svg.parentElement) : null;
      }
      function isDark() {
        var c = getComputedStyle(document.body).backgroundColor || '';
        var m = c.match(/\d+(\.\d+)?/g);
        if (!m || m.length < 3 || (m.length > 3 && parseFloat(m[3]) === 0)) { c = getComputedStyle(document.documentElement).backgroundColor || ''; m = c.match(/\d+(\.\d+)?/g); }
        if (!m || m.length < 3) { return matchMedia('(prefers-color-scheme: dark)').matches; }
        return (0.299 * m[0] + 0.587 * m[1] + 0.114 * m[2]) < 128;
      }
      function holdReset(keepHidden) {
        var h = hold;
        if (!h) { return; }
        h.bubble.style.transition = h.was.transition;
        h.bubble.style.transform = h.was.transform;
        h.bubble.style.transformOrigin = h.was.origin;
        if (!keepHidden) { h.bubble.style.opacity = h.was.opacity; }
        var pills = document.querySelectorAll('[data-unhooked-react-hidden]');
        for (var i = 0; i < pills.length; i++) { pills[i].removeAttribute('data-unhooked-react-hidden'); }
        document.documentElement.style.webkitUserSelect = '';
      }
      window.__unhookedHold = {
        // A finger has rested on (x, y) for a moment. A message there? Then its bubble starts to sink in.
        begin: function (x, y) {
          if (hold) { holdReset(false); hold = null; }
          if (!/^\/direct\/t\//.test(location.pathname) || x < 24) { return null; }
          var target = document.elementFromPoint(x, y);
          if (!target || !target.closest || target.closest("[role='textbox'], textarea, input, [role='dialog'], a[href^='/'][role='link'] img[alt*='profile']")) { return null; }
          var found = messageRowOf(target);
          if (!found) { return null; }
          var bubble = bubbleOf(target, found.row);
          if (!bubble) { return null; }
          var r = bubble.getBoundingClientRect();
          if (x < r.left - 6 || x > r.right + 6 || y < r.top - 6 || y > r.bottom + 6) { return null; }
          swipe = null;
          hold = { bubble: bubble, row: found.row, mover: found.mover, reply: found.button,
                   was: { transition: bubble.style.transition, transform: bubble.style.transform, origin: bubble.style.transformOrigin, opacity: bubble.style.opacity } };
          document.documentElement.style.webkitUserSelect = 'none';
          // Your own messages stand on the right.
          var own = innerWidth - r.right < r.left;
          var words = wordsBox(bubble);
          // The time heading above the message ("Sat 23:46"), for the menu's first line. The app writes it
          // out the way Instagram's app does ("YESTERDAY AT 11:46 PM").
          var time = '';
          var when = '';
          var spans = document.querySelectorAll('span');
          for (var t = 0; t < spans.length; t++) {
            var span = spans[t];
            if (span.children.length) { continue; }
            var text = span.textContent || '';
            if (text.length > 30) { continue; }
            var match = text.match(/(\d{1,2}:\d{2})(\s*[AaPp]\.?[Mm]\.?)?/);
            if (!match) { continue; }
            var box = span.getBoundingClientRect();
            if (box.height && box.top < r.top) { time = (match[1] + (match[2] || '')).replace(/\s+/, ' ').trim(); when = text.trim(); }
          }
          // The reaction under the message lifts out with it, as in Instagram's app.
          markReactions();
          var pill = null;
          // (Instagram may keep it outside the message's own row, so the whole chat is looked through.)
          var pills = document.querySelectorAll('[data-unhooked-react]');
          for (var p = 0; p < pills.length; p++) {
            var pr = pills[p].getBoundingClientRect();
            if (pr.width && pr.top > r.top && pr.top < r.bottom + 6 && pr.left < r.right && pr.right > r.left) { pill = pills[p]; break; }
          }
          hold.pill = pill;
          var pb = pill ? pill.getBoundingClientRect() : null;
          // Your own reaction, for the dot under it in the bar: a single emoji on the other person's message
          // (a number or two emoji means someone else reacted too, and then there is no telling).
          var mine = '';
          if (pill && !own) {
            var said = (pill.textContent || '').trim();
            if (said && !/\d/.test(said) && Array.from(said.replace(/[\uFE0F\u200D]|\uD83C[\uDFFB-\uDFFF]/g, '')).length === 1) { mine = said; }
          }
          return JSON.stringify({
            time: time, when: when, mine: mine,
            rx: pb ? pb.left : 0, ry: pb ? pb.top : 0, rw: pb ? pb.width : 0, rh: pb ? pb.height : 0,
            x: r.left, y: r.top, w: r.width, h: r.height, radii: radiiOf(bubble), own: own, dark: isDark(),
            text: !!words, react: !!labelledButton(found.row, 'React'), reply: !!found.button,
            more: !!labelledButton(found.row, 'See more options')
          });
        },
        // Kept for older app builds: the reaction now lifts out with the bubble, so nothing is hidden.
        snap: function () {},
        // The menu is open: the app shows its own picture of the bubble, so the real one makes way, and the
        // lifting finger must not count as a tap on the page. With learn, the person's own quick reactions
        // are read from Instagram's reaction picker (opened unseen, closed again) for the app's bar.
        lift: function (learn) {
          var h = hold;
          if (!h) { return; }
          h.lifted = true;
          holdSwallow = Date.now() + 100000;
          h.bubble.style.transition = 'none';
          h.bubble.style.transform = h.was.transform;
          h.bubble.style.opacity = '0';
          if (h.pill) { h.pill.setAttribute('data-unhooked-react-hidden', ''); }
          if (learn) { holdLearn(h); }
        },
        // The menu has closed (or never opened): the bubble is back.
        end: function () {
          var lifted = hold && hold.lifted;
          holdReset(false);
          hold = null;
          holdSwallow = lifted ? Date.now() + 350 : 0;
          try { var sel = window.getSelection && window.getSelection(); if (sel) { sel.removeAllRanges(); } } catch (e) {}
        },
        // The words of the held message, for "Copy" only.
        text: function () {
          if (!hold) { return ''; }
          return (hold.bubble.innerText || '').trim();
        },
        // Presses Instagram's own button for the held message. kind: react (with the emoji), choose
        // (Instagram's full emoji picker, shown), reply, or menu (an item of "See more options", by its
        // words; "" shows that menu itself). Returns false when the button is not there.
        act: function (kind, arg) { return holdAct(hold, kind, arg); }
      };
      function holdAct(h, kind, arg) {
          if (!h) { return false; }
          // Still reading the quick reactions: Instagram's picker is open. A moment later.
          if (h.learning) { setTimeout(function () { holdAct(h, kind, arg); }, 80); return true; }
          var row = h.row;
          if (kind === 'reply') {
            if (!h.reply) { return false; }
            h.reply.click();
            var focus = function () {
              var box = document.querySelector("[role='textbox'][contenteditable='true'], textarea");
              if (box && box.focus) { box.focus(); }
            };
            focus();
            setTimeout(focus, 150);
            return true;
          }
          if (kind === 'react' || kind === 'choose') {
            var react = labelledButton(row, 'React');
            if (!react) { return false; }
            if (kind === 'choose') {
              holdQuietly(react, function (item) {
                return (item.textContent || '').trim().indexOf('Choose') === 0 || (item.getAttribute('aria-label') || '').indexOf('Choose') === 0;
              }, null, true);
              return true;
            }
            // Not one of Instagram's quick reactions after all: the picker is shown to pick from.
            holdQuietly(react, function (item) { return (item.textContent || '').trim() === arg; }, function () {});
            return true;
          }
          if (kind === 'menu') {
            var more = labelledButton(row, 'See more options');
            if (!more) { return false; }
            if (!arg) { more.click(); return true; }
            // Not in this message's menu after all: then the menu itself is shown, so nothing is lost.
            holdQuietly(more, function (item) { return (item.textContent || '').trim().indexOf(arg) === 0; }, function () {});
            return true;
          }
          return false;
      }
      // Instagram's own little menus open unseen while the app presses something in them.
      function holdUnquiet() { document.documentElement.removeAttribute('data-unhooked-quiet'); }
      function holdQuietly(button, pick, missing, showAfter) {
        document.documentElement.setAttribute('data-unhooked-quiet', '');
        button.click();
        var tries = 0;
        (function look() {
          var items = document.querySelectorAll('[role="dialog"] [role="button"], [role="dialog"] [role="menuitem"], [role="dialog"] button');
          for (var i = 0; i < items.length; i++) {
            if (!pick(items[i])) { continue; }
            if (showAfter) { holdUnquiet(); }
            items[i].click();
            // What comes next (Instagram's "Unsend?" question, its full emoji picker) is shown.
            setTimeout(holdUnquiet, 60);
            return;
          }
          if (tries++ < 30) { setTimeout(look, 40); return; }
          holdUnquiet();
          if (missing) { missing(); }
        })();
      }
      function holdLearn(h) {
        var react = labelledButton(h.row, 'React');
        if (!react) { return; }
        h.learning = true;
        document.documentElement.setAttribute('data-unhooked-quiet', '');
        react.click();
        var tries = 0;
        (function look() {
          var dialog = document.querySelector('[role="dialog"]');
          var list = [];
          if (dialog) {
            var buttons = dialog.querySelectorAll('[role="button"], button');
            for (var i = 0; i < buttons.length; i++) {
              var t = (buttons[i].textContent || '').trim();
              if (t && t.length <= 8 && !/[A-Za-z0-9]/.test(t) && list.indexOf(t) < 0) { list.push(t); }
            }
          }
          if (list.length >= 3 || tries++ > 25) {
            if (list.length >= 3) { tellApp({ type: 'holdEmoji', list: list.slice(0, 8) }); }
            // Closed again, once Instagram has finished opening it (an Escape sent at once is missed):
            // Escape, and if it is still there, a second press on React, which closes it too.
            setTimeout(function () {
              document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true }));
              var checks = 0;
              (function shut() {
                if (!document.querySelector('[role="dialog"]')) { holdUnquiet(); h.learning = false; return; }
                if (checks === 4) { react.click(); }
                if (checks++ < 20) { setTimeout(shut, 60); return; }
                holdUnquiet();
                h.learning = false;
              })();
            }, 220);
            return;
          }
          setTimeout(look, 40);
        })();
      }
      // The finger that opened the menu lifts over the page: not a tap there.
      var holdBlock = function (event) {
        // Only a real finger: the app's own presses on Instagram's buttons (act, learn) must go through.
        if (event.isTrusted && Date.now() < holdSwallow) {
          if (event.cancelable) { event.preventDefault(); }
          event.stopPropagation();
        }
      };
      document.addEventListener('touchend', holdBlock, { passive: false, capture: true });
      document.addEventListener('click', holdBlock, { capture: true });

      // ---------------------------------------------------------------- testing aid: what is the feed doing?

      // Runs only while "Scroll readout" is switched on in Settings. Ten times a second it notes
      // where the posts on screen are, and tells the app when something is off:
      //   jump   a post moved on the page by itself (the page's layout changed under it)
      //   shake  what is on screen went one way and straight back the other, both by a lot
      //   blank  no post on screen at all, although the feed is scrolled down
      // Each report carries the numbers needed to see why. Nothing else is read.
      if (rules.debug) {
        var before = null;
        var counts = { jump: 0, shake: 0, blank: 0 };
        var lastMove = 0;
        var lastStats = '';
        var look = function () {
          var posts = {};
          var hidden = 0;
          var list = null;
          var onScreen = false;
          var articles = document.getElementsByTagName('article');
          for (var i = 0; i < articles.length; i++) {
            var article = articles[i];
            if (article.hasAttribute('data-unhooked-hidden')) { hidden += 1; continue; }
            var rect = article.getBoundingClientRect();
            if (!rect.height) { continue; }
            if (rect.bottom > 80 && rect.top < innerHeight - 80) { onScreen = true; }
            var link = article.querySelector('a[href*="/p/"], a[href*="/reel/"]');
            if (!link) { continue; }
            posts[(link.getAttribute('href') || '').split('?')[0]] = [rect.top + window.scrollY, rect.top, rect.height];
            list = list || article.parentElement;
          }
          var main = document.querySelector("main[role='main']");
          var navs = 0;
          var hiddenParts = 0;
          if (main) {
            for (var k = 0; k < main.children.length; k++) {
              if (main.children[k].tagName === 'NAV') { navs += 1; }
              if (getComputedStyle(main.children[k]).display === 'none') { hiddenParts += 1; }
            }
          }
          return { posts: posts, hidden: hidden, onScreen: onScreen, count: articles.length, navs: navs, hiddenParts: hiddenParts,
                   pad: list ? Math.round(parseFloat(list.style.paddingTop) || 0) : -1, y: Math.round(window.scrollY) };
        };
        var report = function (kind, text) {
          counts[kind] += 1;
          tellApp({ type: 'debug', kind: kind, text: kind + ' ' + text });
        };
        setInterval(function () {
          if (location.pathname !== home) { before = null; return; }
          var now = look();
          var was = before;
          before = now;
          if (was) {
            var worst = 0, taller = 0, move = 0, shared = 0;
            for (var key in now.posts) {
              var old = was.posts[key];
              if (!old) { continue; }
              shared += 1;
              var moved = now.posts[key][0] - old[0];
              if (Math.abs(moved) > Math.abs(worst)) { worst = moved; }
              var grew = now.posts[key][2] - old[2];
              if (Math.abs(grew) > Math.abs(taller)) { taller = grew; }
              move = now.posts[key][1] - old[1];
            }
            var detail = ' pad ' + was.pad + '>' + now.pad + ' hid ' + was.hidden + '>' + now.hidden + ' posts ' + was.count + '>' + now.count +
              ' nav ' + now.navs + ' mainhid ' + now.hiddenParts + ' y ' + was.y + '>' + now.y;
            if (Math.abs(worst) > 40) { report('jump', Math.round(worst) + ' tall ' + Math.round(taller) + detail); }
            if (shared && Math.abs(move) > 60 && Math.abs(lastMove) > 60 && (move > 0) !== (lastMove > 0)) {
              report('shake', Math.round(lastMove) + ' then ' + Math.round(move) + detail);
            }
            lastMove = shared ? move : 0;
            if (!now.onScreen && now.y > 400 && was.onScreen) { report('blank', 'at' + detail); }
          }
          var stats = 'feed pages ' + feedStats.pages + ' cut ' + feedStats.removed + (feedStats.ended ? ' END' : '') + ' late-hidden ' + domHidden + ' nudges ' + nudges +
            ' | jump ' + counts.jump + ' shake ' + counts.shake + ' blank ' + counts.blank;
          if (stats !== lastStats) {
            lastStats = stats;
            tellApp({ type: 'debug', kind: 'stats', text: stats });
          }
        }, 100);
      }

      // ---------------------------------------------------------------- moves between pages

      // The app runs its own swipe-back. It holds a picture of the page on top until told the
      // real page is ready. "Ready" means: what was on screen when the move began has been replaced.
      // A picture cannot be scrolled, so this must never take long: 0.6 s at the very most.
      function samplePage() {
        if (!document.elementFromPoint || typeof innerWidth !== 'number') { return []; }
        var x = Math.floor(innerWidth / 2);
        var out = [];
        [0.3, 0.5, 0.7].forEach(function (fraction) {
          var el = document.elementFromPoint(x, Math.floor(innerHeight * fraction));
          if (el && el !== document.body && el !== document.documentElement) { out.push(el); }
        });
        return out;
      }
      function replaced(marks) {
        if (!marks.length) { return true; }
        var gone = 0;
        for (var i = 0; i < marks.length; i++) {
          if (!marks[i].isConnected) { gone += 1; }
        }
        return gone * 2 >= marks.length;
      }
      var settleRound = 0;
      function settleSoon(marks, goingBack) {
        var round = ++settleRound;
        var started = Date.now();
        // Removing the chat can leave an empty inbox for several frames.
        // Only sample visible geometry. Never read a row's text.
        if (goingBack && location.pathname === '/direct/inbox/') {
          var previous = null, bounds = '';
          function inboxFrame() {
            if (round !== settleRound || location.pathname !== '/direct/inbox/') return;
            var elapsed = Date.now() - started;
            // Shared wrappers can survive a route change. After a short grace
            // period also accept a new visible row inside a reused container.
            var anchor = null, key = '';
            if (replaced(marks) || elapsed >= 120) {
              var samples = samplePage();
              for (var i = 0; i < samples.length; i++) {
                var el = samples[i];
                if (marks.indexOf(el) >= 0 || el.closest('[aria-busy="true"],[role="progressbar"]')) continue;
                var rect = el.getBoundingClientRect();
                if (rect.height <= 0 || rect.height >= innerHeight / 2 || rect.width <= 0 ||
                    Number(getComputedStyle(el).opacity) === 0) continue;
                anchor = el;
                key = [rect.left, rect.top, rect.width, rect.height].map(Math.round).join(',');
                break;
              }
            }
            if ((anchor && anchor === previous && bounds === key) || elapsed >= 600) {
              tellApp({ type: 'settled' });
              tickSoon();
              return;
            }
            previous = anchor;
            bounds = key;
            window.requestAnimationFrame(inboxFrame);
          }
          window.requestAnimationFrame(inboxFrame);
          return;
        }
        (function check() {
          if (round !== settleRound) { return; }
          if (replaced(marks) || Date.now() - started > 600) {
            // One more frame, so the new page is on screen before the app lifts its picture.
            setTimeout(function () {
              if (round === settleRound) { tellApp({ type: 'settled' }); }
            }, 34);
            tickSoon();
          } else {
            setTimeout(check, 16);
          }
        })();
      }

      // ---------------------------------------------------------------- login boxes for AutoFill

      // iOS fills the username and the password together only when the page says which box is
      // which. Instagram's login boxes do not, so AutoFill filled just one of them (W's phone,
      // 8 Dec 2026). On the login pages the password box and the text box before it are labelled.
      (function () {
        function onLogin() {
          return location.pathname === '/' || /^\/(accounts\/(login|onetap|two_factor)|challenge)/.test(location.pathname);
        }
        // Instagram's login boxes sit in no form at all (W's phone, 8 Dec 2026: forms=0), and AutoFill
        // filled nothing. The boxes are given an empty form of their own to belong to, through the
        // form attribute, so they stay exactly where Instagram put them. Sending that form does
        // nothing: Instagram's own Log in button and its Return key handling still do the logging in.
        function loginForm() {
          var form = document.getElementById('unhooked-login-form');
          if (!form) {
            form = document.createElement('form');
            form.id = 'unhooked-login-form';
            form.setAttribute('autocomplete', 'on');
            form.style.display = 'none';
            form.addEventListener('submit', function (event) { event.preventDefault(); });
            (document.body || document.documentElement).appendChild(form);
          }
          return form;
        }
        function join(box) {
          if (!box.form) { loginForm(); box.setAttribute('form', 'unhooked-login-form'); }
        }
        function label() {
          if (!onLogin()) { return; }
          var pass = document.querySelector('input[type="password"]');
          if (!pass) { return; }
          join(pass);
          if (pass.getAttribute('autocomplete') !== 'current-password') { pass.setAttribute('autocomplete', 'current-password'); }
          var all = Array.prototype.slice.call(document.querySelectorAll('input'));
          for (var i = all.indexOf(pass) - 1; i >= 0; i--) {
            var type = all[i].type;
            if (type === 'text' || type === 'email' || type === 'tel') {
              if (all[i].getAttribute('autocomplete') !== 'username') { all[i].setAttribute('autocomplete', 'username'); }
              join(all[i]);
              break;
            }
          }
        }
        function safeLabel() { try { label(); } catch (e) {} }
        safeLabel();
        setInterval(safeLabel, 800);
      })();

      // ---------------------------------------------------------------- posts seen

      // Counts each feed post once, when at least half of it (or half the screen) has been in view.
      // Only the post's short code goes to the app, so a post seen twice counts once. That gives the
      // "posts seen today" number in the line at the top. Nothing else about the post is kept.
      (function () {
        if (typeof IntersectionObserver === 'undefined') { return; }
        var counted = {};
        var watched = typeof WeakSet !== 'undefined' ? new WeakSet() : null;
        function codeOf(article) {
          var link = article.querySelector('a[href*="/p/"], a[href*="/reel/"]');
          var found = link && /\/(?:p|reel)\/([^\/?#]+)/.exec(link.getAttribute('href') || '');
          return found ? found[1] : null;
        }
        var watcher = new IntersectionObserver(function (entries) {
          if (location.pathname !== home) { return; }
          entries.forEach(function (entry) {
            if (!entry.isIntersecting) { return; }
            var enough = entry.intersectionRatio >= 0.6 || entry.intersectionRect.height >= window.innerHeight * 0.6;
            if (!enough) { return; }
            var code = codeOf(entry.target);
            if (!code || counted[code]) { return; }
            counted[code] = true;
            tellApp({ type: 'postSeen', id: code });
          });
        }, { threshold: [0, 0.3, 0.6, 0.9] });
        // A cheap look for new posts now and then, rather than watching every change Instagram makes.
        setInterval(function () {
          if (location.pathname !== home || document.hidden) { return; }
          var posts = document.querySelectorAll('article');
          for (var i = 0; i < posts.length; i++) {
            if (watched) {
              if (watched.has(posts[i])) { continue; }
              watched.add(posts[i]);
            }
            watcher.observe(posts[i]);
          }
        }, 1200);
      })();

      // "depth" counts how many steps forward we are since this page was loaded.
      var depth = 0;
      tellApp({ type: 'route', kind: 'init', depth: 0 });

      // Address changes made by Instagram's own code.
      ['pushState', 'replaceState'].forEach(function (name) {
        var original = history[name];
        history[name] = function (state, title, url) {
          if (url != null && isBlocked(pathOf(url))) {
            goHome();
            return;
          }
          var result = original.apply(this, arguments);
          if (name === 'pushState') {
            depth += 1;
            tellApp({ type: 'route', kind: 'push', depth: depth, overlay: overlayPush });
            overlayPush = false;
            // The cover exists only on back. A late forward reply could
            // otherwise lift it before the matching pop reaches the page.
            settleRound++;
            tickSoon();
            moved();
          }
          markPage();
          reportBar();
          return result;
        };
      });

      // Back and forward.
      window.addEventListener('popstate', function (event) {
        // Sent by __unhookedGo right after its own step forward. Not a step back: leave the count alone.
        if (ownMove) { markPage(); moved(); reportBar(); return; }
        var marks = samplePage();
        depth = Math.max(0, depth - 1);
        tellApp({ type: 'route', kind: 'pop', depth: depth });
        if (skipPop || viewerEntry) {
          // This step was our own extra one for the Reel viewer. Instagram never needs to hear about it.
          if (event && event.stopImmediatePropagation) { event.stopImmediatePropagation(); }
          if (skipPop) {
            skipPop = false;
          } else {
            viewerEntry = false;
            if (viewer && document.contains(viewer)) { closeViewer(viewer); }
            viewer = null;
            document.documentElement.removeAttribute('data-unhooked-viewer-open');
          }
          settleSoon(marks);
          return;
        }
        if (isBlocked(location.pathname)) { goHome(); }
        markPage();
        moved();
        reportBar();
        settleSoon(marks, true);
      });

      // Taps. The gear opens Settings, links to blocked addresses never start.
      var blockedTaps = 0;
      var lastBlockedTap = 0;
      document.addEventListener('click', function (event) {
        var target = event.target;
        if (!target || !target.closest) { return; }
        function stop() { event.preventDefault(); event.stopPropagation(); }
        var link = target.closest('a[href]');
        if (link && gear && link.hasAttribute && link.hasAttribute('data-unhooked-gear')) {
          stop();
          tellApp({ type: 'openSettings' });
          return;
        }
        if (link && isBlocked(pathOf(link.getAttribute('href')))) {
          stop();
          return;
        }
        var sharedReel = isSharedReel(target);
        if (sharedReel && dmReels !== 'block') {
          // The viewer is about to open over the chat. The app keeps a picture of the chat as it is
          // now, to show underneath when the viewer is swiped away. This is the only moment the app
          // takes a picture on a tap, so ordinary touches and scrolling cost nothing.
          tellApp({ type: 'touch' });
        }
        if (dmReels === 'block' && sharedReel) {
          stop();
          // A second tap means the person is wondering why nothing happens. Tell them.
          var now = Date.now();
          blockedTaps = now - lastBlockedTap < 4000 ? blockedTaps + 1 : 1;
          lastBlockedTap = now;
          if (blockedTaps >= 2) { blockedTaps = 0; tellApp({ type: 'blockedReel' }); }
        }
      }, true);

      // The page we are on right now.
      if (isBlocked(location.pathname)) { goHome(); }
    })();
    """#
}
