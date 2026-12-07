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
/// It never reads messages, captions or passwords.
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
        if (ownBar) { lines.push('[data-unhooked-bar] { display: none !important; }'); }
        // App feel: no grey flash on taps, no "Open in new tab / Copy link" popup on a long press.
        lines.push('* { -webkit-tap-highlight-color: transparent; -webkit-touch-callout: none; }');
        // Things this script hides by tagging them.
        lines.push('[data-unhooked-typing], [data-unhooked-hidden] { display: none !important; }');
        if (rules.greyscale) {
          lines.push('html { filter: grayscale(1) !important; }');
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
      function markPage() {
        var root = document.documentElement;
        if (!root) { return; }
        var names = scopes.filter(function (s) { return s.pattern.test(location.pathname); })
          .map(function (s) { return s.page; }).join(' ');
        if (names !== lastPage) {
          lastPage = names;
          root.setAttribute('data-unhooked-page', names);
        }
        var chat = /^\/direct\/t\/(\d+)/.exec(location.pathname);
        var thread = chat ? chat[1] : '';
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

      // The banner arrives a moment after a page does. Waiting for the next tick let it flash, so
      // right after a page change it is looked for several times in quick succession.
      function bannerBurst() {
        if (!bannerTexts.length && !groupHeadings.length && !callOn) { return; }
        [60, 160, 320, 520, 800, 1200, 1800, 2600].forEach(function (delay) {
          setTimeout(function () { hideBanners(); hideGroups(); placeCall(); }, delay);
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
          if (text) { name = text.slice(0, 60); break; }
        }
        return { name: name, picture: img ? img.src : '' };
      }

      function placeCall() {
        if (!callOn || !document.body) { return; }
        if (!/^\/direct\/t\/\d+/.test(location.pathname)) {
          if (callEl) { callEl.style.display = 'none'; }
          return;
        }
        if (!callEl || !callEl.isConnected) {
          callEl = document.createElement('div');
          callEl.id = 'unhooked-call';
          callEl.setAttribute('aria-label', 'Call');
          callEl.setAttribute('role', 'button');
          callEl.innerHTML = PHONE_ICON;
          callEl.style.cssText = 'position:fixed;z-index:50;width:44px;height:44px;display:none;align-items:center;justify-content:center;cursor:pointer;';
          callEl.addEventListener('click', function (event) {
            event.preventDefault();
            event.stopPropagation();
            var box = callEl.getBoundingClientRect();
            tellApp({ type: 'callTap', x: box.left, y: box.top, w: box.width, h: box.height, peer: chatPeer() });
          });
          document.body.appendChild(callEl);
        }
        var info = document.querySelector("svg[aria-label='Conversation information']");
        var holder = info ? (info.closest("[role='button'], a, button") || info) : null;
        var rect = holder ? holder.getBoundingClientRect() : null;
        var covered = false;
        if (rect && rect.width) {
          // Left of the (i), on the same line. Hidden while something lies over the top bar (a photo, a sheet).
          callEl.style.left = Math.round(rect.left - 44 - 4) + 'px';
          callEl.style.top = Math.round(rect.top + rect.height / 2 - 22) + 'px';
          callEl.style.right = 'auto';
          callEl.style.color = getComputedStyle(info).color;
          var onTop = document.elementFromPoint(rect.left + rect.width / 2, rect.top + rect.height / 2);
          covered = !(onTop && (holder.contains(onTop) || onTop === holder));
        } else {
          // The (i) was not found: a fixed place where it usually is.
          callEl.style.left = 'auto';
          callEl.style.right = '56px';
          callEl.style.top = '6px';
          callEl.style.color = getComputedStyle(document.body).color;
        }
        callEl.style.display = covered ? 'none' : 'flex';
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
      function moved() {
        movedAt = Date.now();
        // Look again once the grace period below is over.
        setTimeout(reportBar, 2600);
        bannerBurst();
      }
      function wantsBar(path) {
        // Never inside a chat, a story or the login pages.
        if (/^\/(direct\/t|stories|accounts|challenge)\//.test(path)) { return false; }
        // Instagram has no bar in the messages list. Unhooked adds one.
        if (path.indexOf('/direct/') === 0) { return true; }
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
        var state = JSON.stringify({ type: 'bar', show: show, tab: tab, profile: profilePath, avatar: avatar, unread: unreadMessages() });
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

      function tick() {
        if (!document.body) { return; }
        markPage();
        tagBar();
        reportBar();
        tagGear();
        hideBanners();
        hideGroups();
        placeCall();
        reportColors();
        syncBarWithTyping();
        if (inChats()) { handleReelViewers(); }
      }
      // A few times a second is plenty for all of the above. tickSoon() is for right after a page change.
      setInterval(tick, 600);
      function tickSoon() { setTimeout(tick, 120); }
      document.addEventListener('DOMContentLoaded', tick);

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
        var articles = null;
        var sawVideo = false;
        var chats = inChats();
        for (var r = 0; r < records.length; r++) {
          var added = records[r].addedNodes;
          for (var n = 0; n < added.length; n++) {
            var node = added[n];
            if (node.nodeType !== 1) { continue; }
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
        if (ownBar && !(barEl && barEl.isConnected)) { tagBar(); reportBar(); }
        if (sawVideo) { handleReelViewers(); }
      }
      function startWatching() {
        if (!document.body || typeof MutationObserver === 'undefined') { return; }
        tagBar();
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
      function handleReelViewers() {
        if (viewer && !document.contains(viewer)) {
          // Closed with its own X button: take our extra step out of the history again.
          viewer = null;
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
      document.addEventListener('click', function (event) {
        var button = smallButton(event.target);
        if (!button) { return; }
        var label = labelOfButton(button);
        if (label === 'Like') { tellApp({ type: 'haptic', kind: 'like' }); }
        else if (label === 'Unlike') { tellApp({ type: 'haptic', kind: 'unlike' }); }
        else if (label === 'Save' || label === 'Remove') { tellApp({ type: 'haptic', kind: 'save' }); }
        else if (label === 'Send' && /^\/direct\//.test(location.pathname)) { tellApp({ type: 'haptic', kind: 'send' }); }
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
      function settleSoon(marks) {
        var round = ++settleRound;
        var started = Date.now();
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
          var marks = name === 'pushState' ? samplePage() : null;
          var result = original.apply(this, arguments);
          if (name === 'pushState') {
            depth += 1;
            tellApp({ type: 'route', kind: 'push', depth: depth, overlay: overlayPush });
            overlayPush = false;
            settleSoon(marks);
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
          }
          settleSoon(marks);
          return;
        }
        if (isBlocked(location.pathname)) { goHome(); }
        markPage();
        moved();
        reportBar();
        settleSoon(marks);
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
