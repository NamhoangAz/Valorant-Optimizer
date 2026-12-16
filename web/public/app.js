/* web/public/app.js
 * Valorant Optimize — Web Control Panel controller.
 * Không thư viện ngoài, không inline script (CSP script-src 'self').
 * Mọi giá trị nội suy vào HTML đều đi qua escapeHtml().
 */
'use strict';

(function () {
  var RING_CIRCUMFERENCE = 2 * Math.PI * 62; // r = 62 trong index.html
  var POLL_INTERVAL = 800;
  var APPLIED_KEY = 'vo.appliedModules.v1'; // localStorage: ten module da ap dung thanh cong

  var state = {
    data: null,
    modules: [],
    applied: {},
    view: 'overview',
    filter: '',
    busy: false,
    job: null,
    pollTimer: null,
    logTimer: null
  };

  var el = {};

  /* ------------------------------------------------------------- helpers */

  function arr(value) {
    if (Array.isArray(value)) return value;
    if (value === null || value === undefined) return [];
    return [value];
  }

  function pick(obj, pascalName) {
    if (!obj) return undefined;
    if (obj[pascalName] !== undefined) return obj[pascalName];
    var camel = pascalName.charAt(0).toLowerCase() + pascalName.slice(1);
    if (obj[camel] !== undefined) return obj[camel];
    return undefined;
  }

  function str(value, fallback) {
    if (value === null || value === undefined || value === '') return fallback === undefined ? '—' : fallback;
    return String(value);
  }

  function escapeHtml(value) {
    return str(value, '').replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function $(selector, scope) {
    return (scope || document).querySelector(selector);
  }

  function $$(selector, scope) {
    return Array.prototype.slice.call((scope || document).querySelectorAll(selector));
  }

  function boolLabel(value, onText, offText) {
    return value ? (onText || 'Bật') : (offText || 'Tắt');
  }

  function band(score) {
    if (score >= 80) return 'high';
    if (score >= 40) return 'mid';
    return 'low';
  }

  /* ------------------------------------------------- applied module marks */

  function loadAppliedMap() {
    try {
      var raw = window.localStorage.getItem(APPLIED_KEY);
      if (!raw) return {};
      var list = JSON.parse(raw);
      var map = {};
      arr(list).forEach(function (name) {
        if (name) map[String(name)] = true;
      });
      return map;
    } catch (err) {
      return {};
    }
  }

  function saveAppliedMap(map) {
    try {
      window.localStorage.setItem(APPLIED_KEY, JSON.stringify(Object.keys(map)));
    } catch (err) {
      /* private mode / quota: marks stay in-memory for this tab only */
    }
  }

  // Check chan doan nao Passed thi module tuong ung duoc coi la da bat
  // (Timer, GPU, PowerPlan, MMCSS, RAM) — phu hop voi trang thai may that.
  function diagnosticAppliedMap(diag) {
    var map = {};
    arr(pick(diag, 'Checks')).forEach(function (check) {
      if (!pick(check, 'Passed')) return;
      var mod = pick(check, 'Module');
      if (mod) map[String(mod)] = true;
    });
    return map;
  }

  function recordApplied(result, isRestore) {
    if (isRestore) {
      state.applied = {};
      saveAppliedMap(state.applied);
      return;
    }
    arr(pick(result, 'modules')).forEach(function (entry) {
      var name = pick(entry, 'name');
      if (!name) return;
      if (pick(entry, 'ok')) state.applied[String(name)] = true;
      else delete state.applied[String(name)];
    });
    saveAppliedMap(state.applied);
  }

  /* ----------------------------------------------------------------- api */

  async function api(path, options) {
    var init = Object.assign({ credentials: 'same-origin', headers: {} }, options || {});
    if (init.body && typeof init.body !== 'string') {
      init.headers['Content-Type'] = 'application/json';
      init.body = JSON.stringify(init.body);
    }
    var response = await fetch(path, init);
    var text = await response.text();
    var payload = null;
    if (text) {
      try { payload = JSON.parse(text); } catch (err) { payload = null; }
    }
    if (!response.ok) {
      var message = payload && (payload.error || payload.message);
      throw new Error(message || ('Máy chủ trả về HTTP ' + response.status + '.'));
    }
    return payload;
  }

  /* --------------------------------------------------------------- toast */

  function toast(message, kind) {
    if (!el.toasts) return;
    var glyphs = { ok: '[V]', error: '[x]', warn: '[!]', info: '[i]' };
    var tone = kind || 'info';
    var node = document.createElement('div');
    node.className = 'toast';
    node.setAttribute('data-kind', tone);
    node.innerHTML =
      '<span class="toast-glyph" aria-hidden="true">' + escapeHtml(glyphs[tone] || '[i]') + '</span>' +
      '<p class="toast-text">' + escapeHtml(message) + '</p>';
    el.toasts.appendChild(node);
    window.setTimeout(function () {
      node.classList.add('is-leaving');
      window.setTimeout(function () {
        if (node.parentNode) node.parentNode.removeChild(node);
      }, 200);
    }, tone === 'error' ? 8000 : 4600);
  }

  /* --------------------------------------------------------------- modal */

  var modalState = { resolve: null, lastFocus: null };

  function confirmAction(config) {
    return new Promise(function (resolve) {
      modalState.lastFocus = document.activeElement;
      modalState.resolve = resolve;

      $('#modal-eyebrow').textContent = config.eyebrow || 'XÁC NHẬN';
      $('#modal-title').textContent = config.title || 'Xác nhận thao tác';
      var body = $('#modal-body');
      body.innerHTML = '';
      if (config.summary) {
        var p = document.createElement('p');
        p.textContent = config.summary;
        body.appendChild(p);
      }
      var points = arr(config.points);
      if (points.length) {
        var ul = document.createElement('ul');
        points.forEach(function (text) {
          var li = document.createElement('li');
          li.textContent = String(text);
          ul.appendChild(li);
        });
        body.appendChild(ul);
      }
      if (config.note) {
        var note = document.createElement('p');
        note.className = 'panel-note';
        note.style.marginTop = '12px';
        note.textContent = config.note;
        body.appendChild(note);
      }

      var confirmBtn = $('#modal-confirm');
      confirmBtn.textContent = config.confirmLabel || 'Xác nhận';
      confirmBtn.className = 'btn ' + (config.danger ? 'btn-primary' : 'btn-primary');
      if (config.danger) {
        confirmBtn.style.background = 'var(--err)';
        confirmBtn.style.color = 'var(--accent-ink)';
      } else {
        confirmBtn.style.background = '';
        confirmBtn.style.color = '';
      }

      el.modalBackdrop.hidden = false;
      document.body.style.overflow = 'hidden';
      (config.danger ? $('#modal-cancel') : confirmBtn).focus();
    });
  }

  function closeModal(accepted) {
    var resolve = modalState.resolve;
    modalState.resolve = null;
    el.modalBackdrop.hidden = true;
    document.body.style.overflow = '';
    if (modalState.lastFocus && modalState.lastFocus.focus) {
      try { modalState.lastFocus.focus(); } catch (err) { /* detached node */ }
    }
    modalState.lastFocus = null;
    if (resolve) resolve(Boolean(accepted));
  }

  function trapModalFocus(event) {
    if (el.modalBackdrop.hidden) return;
    if (event.key === 'Escape') {
      event.preventDefault();
      closeModal(false);
      return;
    }
    if (event.key !== 'Tab') return;
    var focusable = $$('#modal-confirm, #modal-cancel', el.modalBackdrop).concat(
      $$('button, [href], input, select, textarea, [tabindex]:not([tabindex="-1"])', el.modalBackdrop)
    ).filter(function (node, index, list) {
      return list.indexOf(node) === index && !node.disabled && node.offsetParent !== null;
    });
    if (!focusable.length) return;
    var first = focusable[0];
    var last = focusable[focusable.length - 1];
    if (event.shiftKey && document.activeElement === first) {
      event.preventDefault();
      last.focus();
    } else if (!event.shiftKey && document.activeElement === last) {
      event.preventDefault();
      first.focus();
    }
  }

  /* ---------------------------------------------------------------- tabs */

  function setView(view) {
    state.view = view;
    $$('.tab').forEach(function (tab) {
      var selected = tab.getAttribute('data-view') === view;
      tab.setAttribute('aria-selected', selected ? 'true' : 'false');
      tab.setAttribute('tabindex', selected ? '0' : '-1');
    });
    $$('.view').forEach(function (panel) {
      panel.hidden = panel.getAttribute('data-panel') !== view;
    });
    if (view === 'log') loadLog();
  }

  function onTabKeydown(event) {
    var tabs = $$('.tab');
    var index = tabs.indexOf(document.activeElement);
    if (index === -1) return;
    var next = null;
    if (event.key === 'ArrowRight' || event.key === 'ArrowDown') next = (index + 1) % tabs.length;
    else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') next = (index - 1 + tabs.length) % tabs.length;
    else if (event.key === 'Home') next = 0;
    else if (event.key === 'End') next = tabs.length - 1;
    if (next === null) return;
    event.preventDefault();
    tabs[next].focus();
    setView(tabs[next].getAttribute('data-view'));
  }

  /* -------------------------------------------------------------- render */

  function renderChips(data) {
    el.editionChip.textContent = str(data.edition, 'Full Access').toUpperCase();
    var elevated = Boolean(data.elevated);
    el.adminChip.setAttribute('data-state', elevated ? 'ok' : 'warn');
    el.adminText.textContent = elevated ? 'Administrator' : 'Chỉ đọc';
    el.elevationBanner.hidden = elevated;
  }

  function renderDiagnostics(diag) {
    var score = Number(pick(diag, 'Score') || 0);
    var grade = str(pick(diag, 'Grade'), 'Chưa có dữ liệu');
    var stamp = str(pick(diag, 'Timestamp'), '—');
    var checks = arr(pick(diag, 'Checks'));
    var missing = arr(pick(diag, 'Missing'));

    el.scoreNumber.textContent = String(score);
    el.scoreGrade.textContent = grade;
    el.scoreTime.textContent = 'Chấm lúc ' + stamp + (missing.length ? ' · thiếu ' + missing.length + ' hạng mục' : ' · đủ 5/5 hạng mục');
    el.scoreRing.setAttribute('data-band', band(score));

    var filled = RING_CIRCUMFERENCE * Math.max(0, Math.min(1, score / 100));
    el.ringValue.style.strokeDasharray = RING_CIRCUMFERENCE.toFixed(3);
    el.ringValue.style.strokeDashoffset = (RING_CIRCUMFERENCE - filled).toFixed(3);

    el.checkList.innerHTML = checks.map(function (check) {
      var passed = Boolean(pick(check, 'Passed'));
      var points = Number(pick(check, 'Points') || 0);
      var max = Number(pick(check, 'Max') || 20);
      var current = str(pick(check, 'Current'), '—');
      var target = str(pick(check, 'Target'), '—');
      return '' +
        '<li class="check" data-passed="' + (passed ? 'true' : 'false') + '" aria-label="' + (passed ? 'Đạt' : 'Chưa đạt') + '">' +
          '<span class="check-mark" aria-hidden="true">' + (passed ? '[V]' : '[ ]') + '</span>' +
          '<div>' +
            '<p class="check-label">' + escapeHtml(pick(check, 'Label')) + '</p>' +
            '<p class="check-detail">Hiện tại: ' + escapeHtml(current) + '</p>' +
            '<p class="check-detail">Mục tiêu: ' + escapeHtml(target) + '</p>' +
          '</div>' +
          '<span class="check-points">' + points + '/' + max + '</span>' +
        '</li>';
    }).join('');
  }

  function renderSystem(sys) {
    var rows = [
      ['CPU', str(sys.cpu)],
      ['GPU', str(sys.gpu)],
      ['RAM', str(sys.ramGB) + ' GB'],
      ['Windows', str(sys.os) + ' · build ' + str(sys.osBuild)],
      ['Profile máy', str(sys.deviceProfile)],
      ['Power plan', str(sys.powerPlan)]
    ];

    var flags = [
      ['Game Mode', sys.gameMode, true],
      ['Secure Boot', sys.secureBoot, true],
      ['TPM 2.0', sys.tpm, true],
      ['VBS', sys.vbs, null],
      ['Memory Integrity', sys.memoryIntegrity, null],
      ['Valorant', sys.valorant, true],
      ['Vanguard', sys.vanguard, true]
    ];

    var html = rows.map(function (row) {
      return '<dt>' + escapeHtml(row[0]) + '</dt><dd>' + escapeHtml(row[1]) + '</dd>';
    }).join('');

    html += flags.map(function (flag) {
      var tone = flag[2] === null ? '' : (flag[1] ? ' data-tone="on"' : ' data-tone="off"');
      return '<dt>' + escapeHtml(flag[0]) + '</dt><dd' + tone + '>' + escapeHtml(boolLabel(flag[1])) + '</dd>';
    }).join('');

    el.factList.innerHTML = html;
    el.deviceNote.textContent = sys.isLaptop
      ? 'Máy là laptop: giữ ngưỡng nhiệt và pin ổn định, tránh ép xung quá mức.'
      : 'Máy là desktop: có thể dùng profile Extreme nếu tản nhiệt đủ tốt.';
  }

  function renderCapabilities(items) {
    el.capList.innerHTML = arr(items).map(function (item) {
      return '' +
        '<li class="cap">' +
          '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M2.5 8.5l3.4 3.4 7.6-8" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/></svg>' +
          '<div>' +
            '<p class="cap-title">' + escapeHtml(pick(item, 'Title')) + '</p>' +
            '<p class="cap-detail">' + escapeHtml(pick(item, 'Detail')) + '</p>' +
          '</div>' +
        '</li>';
    }).join('');
  }

  function riskMeta(risk) {
    var value = str(risk, 'low').toLowerCase();
    var map = {
      low: { label: 'Rủi ro thấp', glyph: '●' },
      medium: { label: 'Rủi ro vừa', glyph: '▲' },
      high: { label: 'Rủi ro cao', glyph: '■' }
    };
    return map[value] || map.low;
  }

  function renderModules() {
    var filter = state.filter.trim().toLowerCase();
    var modules = state.modules.filter(function (mod) {
      if (!filter) return true;
      var haystack = [
        pick(mod, 'Name'), pick(mod, 'Title'), pick(mod, 'Category'), pick(mod, 'Description')
      ].join(' ').toLowerCase();
      return haystack.indexOf(filter) !== -1;
    });

    el.moduleCount.textContent = String(state.modules.length);

    var diagApplied = diagnosticAppliedMap(state.data && state.data.diagnostics);
    function isApplied(name) {
      return Boolean(diagApplied[name] || state.applied[name]);
    }

    var risks = { low: 0, medium: 0, high: 0 };
    var appliedCount = 0;
    state.modules.forEach(function (mod) {
      var key = str(pick(mod, 'Risk'), 'low').toLowerCase();
      if (risks[key] !== undefined) risks[key] += 1;
      if (isApplied(str(pick(mod, 'Name')))) appliedCount += 1;
    });
    el.moduleSummary.textContent = state.modules.length +
      ' module đang mở · ' + risks.low + ' thấp · ' + risks.medium + ' vừa · ' + risks.high + ' cao' +
      ' · ' + appliedCount + ' đã bật';

    el.moduleGrid.innerHTML = modules.map(function (mod) {
      var name = str(pick(mod, 'Name'));
      var meta = riskMeta(pick(mod, 'Risk'));
      var applied = isApplied(name);
      return '' +
        '<article class="module-card"' + (applied ? ' data-applied="true"' : '') + '>' +
          '<div class="module-top">' +
            '<div>' +
              '<p class="module-name">' + escapeHtml(pick(mod, 'Title')) + '</p>' +
              '<p class="module-code">' + escapeHtml(name) + '</p>' +
            '</div>' +
            '<span class="risk" data-risk="' + escapeHtml(str(pick(mod, 'Risk'), 'low').toLowerCase()) + '">' +
              '<span class="risk-glyph" aria-hidden="true">' + meta.glyph + '</span>' + escapeHtml(meta.label) +
            '</span>' +
          '</div>' +
          '<p class="module-desc">' + escapeHtml(pick(mod, 'Description')) + '</p>' +
          '<div class="module-foot">' +
            '<div class="module-foot-tags">' +
              '<span class="module-cat">' + escapeHtml(pick(mod, 'Category')) + '</span>' +
              (applied ? '<span class="module-badge">Đã bật</span>' : '') +
            '</div>' +
            '<button class="btn btn-sm" type="button" data-action="apply-module" data-module="' + escapeHtml(name) + '">Áp dụng</button>' +
          '</div>' +
        '</article>';
    }).join('');

    el.moduleEmpty.hidden = modules.length !== 0;
  }

  function renderProfiles(profiles, recommended) {
    el.recommendedProfile.textContent = recommended;
    var moduleProfile = $('#module-profile');
    if (moduleProfile) moduleProfile.value = recommended;

    el.profileGrid.innerHTML = arr(profiles).map(function (profile) {
      var name = str(profile.name);
      var isRecommended = name === recommended;
      return '' +
        '<article class="profile-card" data-recommended="' + (isRecommended ? 'true' : 'false') + '">' +
          '<div class="profile-head">' +
            '<p class="profile-name">' + escapeHtml(name) + '</p>' +
            (isRecommended ? '<span class="tag-recommended">Đề xuất</span>' : '') +
          '</div>' +
          '<p class="profile-desc">' + escapeHtml(profile.description) + '</p>' +
          '<dl class="profile-specs">' +
            '<dt>MSI mode</dt><dd>' + (profile.msiMode ? 'Bật cho GPU rời' : 'Giữ mặc định') + '</dd>' +
            '<dt>VBS / HVCI</dt><dd>' + (profile.disableVbs ? 'Tắt (giảm bảo mật)' : 'Giữ nguyên') + '</dd>' +
            '<dt>CPU priority</dt><dd>' + escapeHtml(str(profile.cpuPriority)) + '</dd>' +
            '<dt>SysMain</dt><dd>' + escapeHtml(str(profile.sysMain)) + '</dd>' +
            '<dt>Net throttling</dt><dd>' + escapeHtml(str(profile.networkThrottling)) + '</dd>' +
          '</dl>' +
          '<button class="btn btn-primary" type="button" data-action="apply-profile" data-profile="' + escapeHtml(name) + '">' +
            'Chạy 22 module' +
          '</button>' +
        '</article>';
    }).join('');
  }

  function renderBackups(backups) {
    var list = arr(backups);
    el.backupList.innerHTML = list.map(function (backup) {
      return '' +
        '<div class="backup-row">' +
          '<span class="backup-name">' + escapeHtml(backup.name) + '</span>' +
          '<span class="backup-time">' + escapeHtml(backup.modified) + '</span>' +
          '<button class="btn btn-sm" type="button" data-action="restore" data-backup="' + escapeHtml(backup.name) + '">Khôi phục</button>' +
        '</div>';
    }).join('');
    el.backupEmpty.hidden = list.length !== 0;
  }

  function renderState(data) {
    state.data = data;
    renderChips(data);
    renderDiagnostics(data.diagnostics);
    renderSystem(data.system || {});
    renderCapabilities(data.capabilities);
    state.modules = arr(data.modules);
    renderModules();
    renderProfiles(data.profiles, str(data.recommendedProfile, 'Competitive'));
    renderBackups(data.backups);
    if (data.logPath) el.logPath.textContent = data.logPath;
    syncControls();
  }

  function syncControls() {
    var elevated = state.data ? Boolean(state.data.elevated) : false;
    $$('[data-action]').forEach(function (node) {
      if (node.tagName !== 'BUTTON') return;
      var needsAdmin = node.getAttribute('data-action') === 'apply-recommended' ||
        node.getAttribute('data-action') === 'apply-profile' ||
        node.getAttribute('data-action') === 'apply-module' ||
        node.getAttribute('data-action') === 'restore';
      node.disabled = state.busy || (needsAdmin && !elevated);
      if (needsAdmin && !elevated) {
        node.title = 'Cần chạy web\\start-web.ps1 để có quyền Administrator.';
      } else {
        node.removeAttribute('title');
      }
    });
  }

  function setBusy(busy) {
    state.busy = Boolean(busy);
    document.body.setAttribute('aria-busy', state.busy ? 'true' : 'false');
    syncControls();
  }

  /* -------------------------------------------------------------- loading */

  async function loadState(force) {
    try {
      var data = await api('/api/state' + (force ? '?force=1' : ''), { method: 'GET' });
      if (!data || typeof data !== 'object') throw new Error('Phản hồi trạng thái rỗng.');
      renderState(data);
      el.errorBanner.hidden = true;
    } catch (err) {
      el.errorBanner.hidden = false;
      el.errorText.textContent = err.message + ' Thử bấm "Làm mới", hoặc kiểm tra cửa sổ server.';
      el.scoreGrade.textContent = 'Không đọc được trạng thái';
      el.scoreTime.textContent = '';
    }
  }

  async function loadLog() {
    try {
      var limit = el.logLines ? el.logLines.value : '200';
      var data = await api('/api/log?lines=' + encodeURIComponent(limit), { method: 'GET' });
      var lines = arr(data.lines);
      el.logView.textContent = lines.length ? lines.join('\n') : '(nhật ký trống)';
      if (data.path) el.logPath.textContent = data.path;
      el.logView.scrollTop = el.logView.scrollHeight;
    } catch (err) {
      el.logView.textContent = 'Không tải được nhật ký: ' + err.message;
    }
  }

  /* ----------------------------------------------------------------- jobs */

  function showRunbar(title, message, percent, status) {
    el.runbar.hidden = false;
    el.runTitle.textContent = title;
    el.runMessage.textContent = message;
    el.runPercent.textContent = Math.round(percent) + '%';
    el.runTrack.setAttribute('aria-valuenow', String(Math.round(percent)));
    el.runFill.style.width = Math.max(0, Math.min(100, percent)) + '%';
    el.runFill.setAttribute('data-status', status || 'running');
    el.runSpinner.setAttribute('data-done', status === 'running' ? 'false' : 'true');
  }

  function hideRunbarSoon(delay) {
    window.setTimeout(function () {
      if (state.job && state.job.active) return;
      el.runbar.hidden = true;
    }, delay || 4200);
  }

  async function startJob(path, payload, title) {
    if (state.job && state.job.active) {
      toast('Đang có một tiến trình chạy. Đợi nó xong đã.', 'warn');
      return;
    }
    setBusy(true);
    state.job = { active: true, id: null, title: title, restore: path === '/api/restore' };
    showRunbar(title, 'Đang khởi động tiến trình…', 0, 'running');
    try {
      var res = await api(path, { method: 'POST', body: payload });
      if (!res || !res.ok || !res.jobId) {
        throw new Error((res && res.error) || 'Máy chủ không trả về mã tiến trình.');
      }
      state.job.id = res.jobId;
      pollJob();
    } catch (err) {
      state.job = null;
      showRunbar(title, err.message, 0, 'failed');
      hideRunbarSoon(6000);
      toast(err.message, 'error');
      setBusy(false);
    }
  }

  function pollJob() {
    if (!state.job || !state.job.id) return;
    window.clearTimeout(state.pollTimer);
    state.pollTimer = window.setTimeout(async function () {
      try {
        var res = await api('/api/job?id=' + encodeURIComponent(state.job.id), { method: 'GET' });
        var job = res && res.job;
        if (!job) throw new Error('Mất dấu tiến trình.');

        var percent = Number(job.percent || 0);
        showRunbar(state.job.title, str(job.message), percent, job.status);

        if (job.status === 'running') {
          pollJob();
          return;
        }

        state.job.active = false;
        setBusy(false);

        if (job.status === 'finished') {
          var result = job.result || {};
          showRunbar(state.job.title, str(result.message, 'Hoàn tất'), 100, 'finished');
          toast(str(result.message, 'Hoàn tất.'), 'ok');
          var failures = arr(result.modules).filter(function (entry) { return !entry.ok; });
          if (failures.length) {
            var names = failures.slice(0, 4).map(function (entry) { return entry.name; }).join(', ');
            toast('Module chưa đạt: ' + names + (failures.length > 4 ? '…' : ''), 'warn');
          }
          recordApplied(result, Boolean(state.job.restore));
          await loadState(true);
          if (state.view === 'log') loadLog();
        } else if (job.status === 'stale') {
          showRunbar(state.job.title, str(job.message), percent, 'failed');
          toast(str(job.message), 'warn');
        } else {
          showRunbar(state.job.title, str(job.message, 'Tiến trình lỗi'), percent, 'failed');
          toast(str(job.message, 'Tiến trình lỗi.'), 'error');
        }
        hideRunbarSoon(job.status === 'finished' ? 4000 : 8000);
      } catch (err) {
        state.job.active = false;
        setBusy(false);
        showRunbar(state.job ? state.job.title : 'Tiến trình', err.message, 0, 'failed');
        toast(err.message, 'error');
        hideRunbarSoon(8000);
      }
    }, POLL_INTERVAL);
  }

  /* --------------------------------------------------------------- actions */

  function collectOverrides() {
    var msi = $('#ov-msi').value;
    var vbs = $('#ov-vbs').value;
    var out = {};
    if (msi !== 'auto') out.gpuMsi = msi === 'on';
    if (vbs !== 'auto') out.disableVbs = vbs === 'on';
    return out;
  }

  async function applyRecommended() {
    var profile = el.recommendedProfile.textContent.trim();
    var overrides = collectOverrides();
    var accepted = await confirmAction({
      eyebrow: 'PROFILE ĐỀ XUẤT',
      title: 'Chạy profile ' + profile + '?',
      summary: 'Áp dụng toàn bộ 22 module theo cấu hình ' + profile + '.',
      points: [
        'Snapshot registry/dịch vụ được tạo trước khi thay đổi.',
        overrides.gpuMsi === undefined ? 'MSI mode theo profile.' : ('MSI mode ghi đè: ' + (overrides.gpuMsi ? 'bật' : 'tắt') + '.'),
        overrides.disableVbs === undefined ? 'VBS theo profile.' : ('VBS ghi đè: ' + (overrides.disableVbs ? 'tắt' : 'giữ nguyên') + '.'),
        'Khuyến nghị khởi động lại máy sau khi xong.'
      ],
      confirmLabel: 'Chạy tối ưu'
    });
    if (!accepted) return;
    startJob('/api/optimize', { profile: profile, overrides: overrides }, 'Tối ưu ' + profile);
  }

  async function applyProfile(profileName) {
    var overrides = collectOverrides();
    var isExtreme = profileName === 'Extreme';
    var accepted = await confirmAction({
      eyebrow: 'PROFILE',
      title: 'Chạy ' + profileName + '?',
      summary: 'Áp dụng 22/22 module với cấu hình ' + profileName + '.',
      points: isExtreme
        ? ['Extreme có thể tắt VBS/HVCI nếu cấu hình yêu cầu.', 'Tắt bảo mật ảo hoá có thể ảnh hưởng Riot Vanguard (VAN9005).', 'Snapshot vẫn được tạo để khôi phục.']
        : ['Không tắt VBS/HVCI.', 'Snapshot được tạo trước khi thay đổi.'],
      note: 'Thao tác ghi vào registry và dịch vụ Windows. Khởi động lại sau khi hoàn tất.',
      confirmLabel: 'Chạy ' + profileName,
      danger: isExtreme
    });
    if (!accepted) return;
    startJob('/api/optimize', { profile: profileName, overrides: overrides }, 'Tối ưu ' + profileName);
  }

  async function applyModule(moduleName) {
    var profile = $('#module-profile').value;
    var overrides = collectOverrides();
    var mod = state.modules.filter(function (item) { return str(pick(item, 'Name')) === moduleName; })[0] || {};
    var isHighRisk = str(pick(mod, 'Risk'), 'low').toLowerCase() === 'high';
    var accepted = await confirmAction({
      eyebrow: 'MODULE',
      title: 'Áp dụng ' + (pick(mod, 'Title') || moduleName) + '?',
      summary: str(pick(mod, 'Description'), 'Thay đổi cấu hình của module này.'),
      points: [
        'Cấu hình lấy từ profile ' + profile + '.',
        'Snapshot được tạo trước khi thay đổi.',
        isHighRisk ? 'Module này được đánh dấu rủi ro cao — đọc kỹ mô tả.' : 'Có thể khôi phục từ tab Sao lưu.'
      ],
      confirmLabel: 'Áp dụng',
      danger: isHighRisk
    });
    if (!accepted) return;
    startJob('/api/module', { module: moduleName, profile: profile, overrides: overrides }, 'Module ' + moduleName);
  }

  async function restoreBackup(backupName) {
    var accepted = await confirmAction({
      eyebrow: 'KHÔI PHỤC',
      title: 'Khôi phục ' + backupName + '?',
      summary: 'Ghi đè registry và dịch vụ bằng giá trị trong snapshot này.',
      points: [
        'Mọi thay đổi tối ưu sau snapshot sẽ bị ghi đè.',
        'Không thể hoàn tác thao tác khôi phục.',
        'Khởi động lại máy sau khi khôi phục xong.'
      ],
      confirmLabel: 'Khôi phục',
      danger: true
    });
    if (!accepted) return;
    startJob('/api/restore', { backup: backupName }, 'Khôi phục snapshot');
  }

  async function shutdownServer() {
    var accepted = await confirmAction({
      eyebrow: 'DỪNG SERVER',
      title: 'Tắt web server?',
      summary: 'API cục bộ sẽ dừng và trang này mất kết nối.',
      points: ['Không ảnh hưởng các thay đổi đã áp dụng.', 'Chạy lại web\\start-web.ps1 để mở lại.'],
      confirmLabel: 'Tắt server',
      danger: true
    });
    if (!accepted) return;
    try {
      await api('/api/shutdown', { method: 'POST', body: {} });
      window.clearTimeout(state.pollTimer);
      el.runbar.hidden = true;
      $('#main').innerHTML =
        '<div class="panel">' +
          '<p class="eyebrow">SESSION ENDED</p>' +
          '<h2 class="panel-title">Web server đã dừng</h2>' +
          '<p class="panel-sub">Đóng tab này. Chạy <code>web\\start-web.ps1</code> khi cần mở lại bảng điều khiển.</p>' +
        '</div>';
      toast('Đã gửi lệnh tắt server.', 'ok');
    } catch (err) {
      toast(err.message, 'error');
    }
  }

  function onAction(event) {
    var target = event.target.closest('[data-action]');
    if (!target) return;
    var action = target.getAttribute('data-action');

    if (action === 'refresh') {
      loadState(true);
      if (state.view === 'log') loadLog();
      return;
    }
    if (state.busy && action !== 'refresh') {
      toast('Đợi tiến trình hiện tại xong đã.', 'warn');
      return;
    }
    if (action === 'apply-recommended') { applyRecommended(); return; }
    if (action === 'apply-profile') { applyProfile(target.getAttribute('data-profile')); return; }
    if (action === 'apply-module') { applyModule(target.getAttribute('data-module')); return; }
    if (action === 'restore') { restoreBackup(target.getAttribute('data-backup')); return; }
    if (action === 'load-log') { loadLog(); return; }
    if (action === 'shutdown') { shutdownServer(); return; }
  }

  /* ----------------------------------------------------------------- boot */

  function cache() {
    el.editionChip = $('#edition-chip');
    el.adminChip = $('#admin-chip');
    el.adminText = $('#admin-text');
    el.elevationBanner = $('#elevation-banner');
    el.errorBanner = $('#error-banner');
    el.errorText = $('#error-text');
    el.scoreRing = $('#score-ring');
    el.ringValue = $('#ring-value');
    el.scoreNumber = $('#score-number');
    el.scoreGrade = $('#score-grade');
    el.scoreTime = $('#score-time');
    el.checkList = $('#check-list');
    el.recommendedProfile = $('#recommended-profile');
    el.factList = $('#fact-list');
    el.deviceNote = $('#device-note');
    el.capList = $('#cap-list');
    el.moduleCount = $('#module-count');
    el.moduleSummary = $('#module-summary');
    el.moduleGrid = $('#module-grid');
    el.moduleEmpty = $('#module-empty');
    el.profileGrid = $('#profile-grid');
    el.backupList = $('#backup-list');
    el.backupEmpty = $('#backup-empty');
    el.logPath = $('#log-path');
    el.logView = $('#log-view');
    el.logLines = $('#log-lines');
    el.runbar = $('#runbar');
    el.runTitle = $('#run-title');
    el.runMessage = $('#run-message');
    el.runTrack = $('#run-track');
    el.runFill = $('#run-fill');
    el.runPercent = $('#run-percent');
    el.runSpinner = $('#run-spinner');
    el.modalBackdrop = $('#modal-backdrop');
    el.toasts = $('#toasts');
  }

  function bind() {
    document.addEventListener('click', function (event) {
      if (!el.modalBackdrop.hidden) {
        if (event.target.closest('#modal-confirm')) { closeModal(true); return; }
        if (event.target.closest('#modal-cancel')) { closeModal(false); return; }
        if (event.target === el.modalBackdrop) { closeModal(false); return; }
      }
      onAction(event);
    });

    document.addEventListener('keydown', function (event) {
      trapModalFocus(event);
      if (event.key === 'Escape' && !el.modalBackdrop.hidden) return;
    });

    $('.tabs').addEventListener('keydown', onTabKeydown);
    $('.tabs').addEventListener('click', function (event) {
      var tab = event.target.closest('.tab');
      if (tab) setView(tab.getAttribute('data-view'));
    });

    $('#module-search').addEventListener('input', function (event) {
      state.filter = event.target.value || '';
      renderModules();
      syncControls();
    });

    el.logLines.addEventListener('change', loadLog);

    document.addEventListener('visibilitychange', function () {
      if (document.hidden) return;
      if (state.job && state.job.active) return;
      loadState(false);
    });
  }

  function boot() {
    cache();
    bind();
    state.applied = loadAppliedMap();
    setView('overview');
    setBusy(true);
    loadState(false).finally(function () { setBusy(false); });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
