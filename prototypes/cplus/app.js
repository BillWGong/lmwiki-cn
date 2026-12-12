/* LMWiki CN · Direction C+ 原型交互
   内容来自真实公开夹具；不伪造登录态、互动数据或媒体封面。 */
(function () {
  'use strict';

  const D = window.CPLUS_DATA;
  const params = new URLSearchParams(location.search);

  const phone = document.getElementById('phone');
  const app = document.getElementById('app');
  const tabbar = document.getElementById('tabbar');
  const devbar = document.getElementById('devbar');
  const sheetLayer = document.getElementById('sheet-layer');
  const sheetEl = document.getElementById('sheet');
  const toastEl = document.getElementById('toast');

  const USER_IDS = {
    'H_W': 8108397,
    'Thyj_w': 9539967,
    'IDOMOY': 9310011,
    'qiyuanjiyan': 10377269,
    'liumingkk2': 10420860,
    'Timi-Lee': 9652232,
    'SatenRuiko': 9301448
  };

  const TABS = [
    ['home', '首页', 'home'],
    ['explore', '探索', 'compass'],
    ['community', '社区', 'community'],
    ['favorites', '收藏', 'bookmark'],
    ['me', '我的', 'user']
  ];

  const HIDDEN_TABS = new Set(['article', 'thread', 'profile', 'official', 'settings', 'category']);
  const FONT_STEPS = ['15.5px', '17px', '18.5px'];
  const FONT_LABELS = ['标准', '较大', '特大'];

  const state = {
    screen: params.get('screen') || 'home',
    theme: params.get('theme') === 'dark' ? 'dark' : 'light',
    themeMode: params.get('theme') || 'system',
    viewState: params.get('state') || 'normal',
    slug: params.get('slug') || 'phigros',
    threadId: Number(params.get('thread') || D.forum.postsThreadId),
    categoryId: Number(params.get('category') || D.forum.category.id),
    segment: params.get('segment') === 'forum' ? 'forum' : 'activity',
    intent: params.get('intent') || '',
    q: params.get('q') || '',
    statusFilter: '全部',
    typeFilter: '全部',
    fontScale: 0,
    favorites: new Set(),
    stack: []
  };

  if (state.theme === 'dark') phone.classList.add('dark');
  if (!['home', 'explore', 'search', 'article', 'community', 'category', 'thread',
    'favorites', 'me', 'settings', 'official', 'profile'].includes(state.screen)) {
    state.screen = 'home';
  }
  if (params.get('chrome') === '0' && devbar) devbar.remove();

  /* ---------- 基础工具 ---------- */
  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"]/g, (c) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'
    }[c]));
  }

  function attr(value) {
    return esc(value).replace(/'/g, '&#39;');
  }

  function icon(name) {
    const body = {
      home: '<path d="M4 10.5 12 4l8 6.5V20a1 1 0 0 1-1 1h-5v-6h-4v6H5a1 1 0 0 1-1-1z"/>',
      compass: '<circle cx="12" cy="12" r="8.5"/><path d="m15.3 8.7-2 4.6-4.6 2 2-4.6z"/>',
      community: '<path d="M4 5.5h11v8H8l-4 3z"/><path d="M9 9h11v7.5h-3.5L13 20v-3.5"/>',
      bookmark: '<path d="M6.5 4.5h11v16l-5.5-3.8-5.5 3.8z"/>',
      bookmarkFill: '<path d="M6.5 4.5h11v16l-5.5-3.8-5.5 3.8z" fill="currentColor" stroke="none"/>',
      user: '<circle cx="12" cy="8" r="3.6"/><path d="M4.5 20c.8-3.6 3.8-5.4 7.5-5.4s6.7 1.8 7.5 5.4"/>',
      search: '<circle cx="11" cy="11" r="7"/><path d="M16.5 16.5 21 21"/>',
      back: '<path d="M15 5 8 12l7 7"/>',
      more: '<circle cx="5" cy="12" r="1.2" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/><circle cx="19" cy="12" r="1.2" fill="currentColor" stroke="none"/>',
      chevron: '<path d="m9 5 7 7-7 7"/>',
      settings: '<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>',
      shuffle: '<path d="M4 7h4l8 10h4M4 17h4l2-2.5M15 7h5M17 5l3 2-3 2M17 15l3 2-3 2"/>',
      alert: '<circle cx="12" cy="12" r="8.5"/><path d="M12 8v5M12 16.2v.1"/>',
      toc: '<path d="M4 6h16M4 12h16M4 18h10"/>',
      edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="m13.5 6.5 4 4"/>',
      chat: '<path d="M4 5h16v11H9l-5 4z"/>',
      external: '<path d="M14 4h6v6M20 4l-9 9"/><path d="M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5"/>',
      lock: '<rect x="5" y="10" width="14" height="10" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3"/>',
      close: '<path d="m6 6 12 12M18 6 6 18"/>',
      refresh: '<path d="M20 11a8 8 0 1 0-2.3 5.7"/><path d="M20 5v6h-6"/>'
    }[name] || '';
    return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${body}</svg>`;
  }

  function avatar(name, id, size) {
    const initial = (name || '?').trim().charAt(0).toUpperCase();
    const image = id
      ? `<img src="https://www.wikidot.com/avatar.php?userid=${id}&amp;size=small" alt="" loading="lazy" onerror="this.remove()">`
      : '';
    return `<span class="avatar ${size || ''}"><span>${esc(initial)}</span>${image}</span>`;
  }

  function statusClass(status) {
    if (status === '发现' || status === '来源确定') return 'ok';
    if (status === '部分发现') return 'warn';
    if (status === '丢失') return 'lost';
    return '';
  }

  function statusMarkup(article) {
    if (!article.status) return '';
    return `<span class="status ${statusClass(article.status)}">${esc(article.status)}</span>`;
  }

  function typeMarkup(article) {
    return article.type ? `<span class="type">${esc(article.type)}</span>` : '';
  }

  function bySlug(slug) {
    return D.articles.find((item) => item.slug === slug) || D.articles[0];
  }

  function categoryById(id) {
    for (const group of D.forum.groups) {
      for (const category of group.categories) {
        if (category.id === Number(id)) return category;
      }
    }
    return null;
  }

  function threadById(id) {
    return D.forum.threads.find((item) => item.id === Number(id)) || null;
  }

  function dateOnly(iso) {
    if (!iso) return '';
    const value = new Date(iso);
    if (Number.isNaN(value.getTime())) return '';
    const month = String(value.getMonth() + 1).padStart(2, '0');
    const day = String(value.getDate()).padStart(2, '0');
    if (value.getFullYear() === 2026) return `${month}-${day}`;
    return `${value.getFullYear()}-${month}-${day}`;
  }

  function dayLabel(iso) {
    if (!iso) return '';
    const value = new Date(iso);
    if (Number.isNaN(value.getTime())) return '';
    if (value.getFullYear() === 2026) return `${value.getMonth() + 1}月${value.getDate()}日`;
    return `${value.getFullYear()}-${String(value.getMonth() + 1).padStart(2, '0')}-${String(value.getDate()).padStart(2, '0')}`;
  }

  function plain(items) {
    return (items || []).map((item) => {
      if (item.t === 'text' || item.t === 'link') return item.text || '';
      if (item.t === 'user') return item.name || '';
      return '';
    }).join('');
  }

  function nl2br(value) {
    return esc(value).replace(/\n/g, '<br>');
  }

  /* ---------- 导航与渲染 ---------- */
  function snapshot() {
    return {
      screen: state.screen,
      slug: state.slug,
      threadId: state.threadId,
      categoryId: state.categoryId,
      segment: state.segment,
      intent: state.intent,
      q: state.q
    };
  }

  function go(screen, patch) {
    state.stack.push(snapshot());
    state.screen = screen;
    state.viewState = 'normal';
    if (patch) {
      if (patch.slug) state.slug = patch.slug;
      if (patch.threadId) state.threadId = Number(patch.threadId);
      if (patch.categoryId) state.categoryId = Number(patch.categoryId);
      if (patch.segment) state.segment = patch.segment;
      if (Object.prototype.hasOwnProperty.call(patch, 'intent')) state.intent = patch.intent;
      if (Object.prototype.hasOwnProperty.call(patch, 'q')) state.q = patch.q;
    }
    render();
  }

  function back() {
    const previous = state.stack.pop();
    if (!previous) {
      state.screen = 'home';
      state.viewState = 'normal';
      render();
      return;
    }
    state.screen = previous.screen;
    state.slug = previous.slug;
    state.threadId = previous.threadId;
    state.categoryId = previous.categoryId;
    state.segment = previous.segment;
    state.intent = previous.intent;
    state.q = previous.q;
    state.viewState = 'normal';
    render();
  }

  function render() {
    document.documentElement.classList.toggle('dark', state.theme === 'dark');
    phone.classList.toggle('dark', state.theme === 'dark');
    phone.style.setProperty('--article-size', FONT_STEPS[state.fontScale] || FONT_STEPS[0]);
    app.innerHTML = (SCREENS[state.screen] || SCREENS.home)();
    app.scrollTop = 0;
    renderTabs();
    renderDevbar();
    bindSearch();
  }

  function renderTabs() {
    if (!tabbar) return;
    if (HIDDEN_TABS.has(state.screen)) {
      tabbar.hidden = true;
      return;
    }
    tabbar.hidden = false;
    const active = state.screen === 'search' ? 'explore' : state.screen;
    tabbar.innerHTML = TABS.map(([key, label, glyph]) => `
      <button class="tab ${key === active ? 'active' : ''}" data-tab="${key}">
        ${icon(glyph)}<span>${label}</span>
      </button>`).join('');
  }

  function renderDevbar() {
    if (!devbar) return;
    const screens = [
      ['home', '首页'], ['explore', '探索'], ['search', '搜索'],
      ['article', '词条'], ['community', '动态'], ['forum', '论坛'],
      ['category', '板块'], ['thread', '主题'], ['favorites', '收藏'],
      ['me', '我的'], ['profile', '用户'], ['official', '官方'], ['settings', '设置']
    ];
    const activeKey = state.screen === 'community' && state.segment === 'forum' ? 'forum' : state.screen;
    const stateLabel = { normal: '正常', loading: '加载中', error: '加载失败', empty: '空状态' }[state.viewState] || '正常';
    devbar.innerHTML = `
      <h2>Direction C+</h2>
      <p>412 × 915 · 深化方向预览</p>
      <div class="dev-screens">
        ${screens.map(([key, label]) => {
          const screenKey = key === 'forum' ? 'community' : key;
          const segment = key === 'forum' ? 'forum' : key === 'community' ? 'activity' : '';
          return `<button class="${activeKey === key ? 'active' : ''}" data-dev-screen="${screenKey}" ${segment ? `data-dev-segment="${segment}"` : ''}>${label}</button>`;
        }).join('')}
      </div>
      <div class="dev-row">
        <button data-dev-theme>切换到${state.theme === 'dark' ? '浅色' : '深色'}</button>
        <button data-dev-state>状态：${stateLabel}</button>
      </div>
      <p class="dev-note">?screen=…&amp;theme=…&amp;state=…&amp;chrome=0</p>`;
  }

  function bindSearch() {
    const input = document.getElementById('search-input');
    if (!input) return;
    input.addEventListener('input', () => {
      state.q = input.value;
      updateSearchResults();
    });
  }

  /* ---------- 状态块 ---------- */
  function errorBlock(title, text) {
    return `<div class="state-block">
      <div class="state-icon">${icon('alert')}</div>
      <h2>${esc(title || '暂时无法加载')}</h2>
      <p>${esc(text || '网络请求失败，请检查连接后重试。')}</p>
      <div class="actions"><button class="btn primary" data-retry>重试</button></div>
    </div>`;
  }

  function emptyBlock(glyph, title, text, action) {
    return `<div class="state-block">
      <div class="state-icon">${icon(glyph || 'search')}</div>
      <h2>${esc(title)}</h2>
      <p>${esc(text)}</p>
      ${action ? `<div class="actions">${action}</div>` : ''}
    </div>`;
  }

  function listSkeleton(rows) {
    return Array.from({ length: rows || 4 }).map(() => `
      <div class="sk-row">
        <div class="sk sk-line" style="width:38%;height:9px"></div>
        <div class="sk sk-line sk-title" style="width:88%"></div>
        <div class="sk sk-line" style="width:56%"></div>
      </div>`).join('');
  }

  /* ---------- 首页 ---------- */
  function homeHeader() {
    return `<header class="home-head">
      <div class="brand-row"><span class="brand-mark">LM</span><span class="brand-name">LMWiki CN</span></div>
      <p class="brand-tag">失传媒体中文维基 · 非官方客户端</p>
      <button class="search-entry" data-go="search">
        ${icon('search')}<span>搜索词条、标签或别名</span><span class="key">搜索</span>
      </button>
    </header>`;
  }

  function homeFeedRow(article, mode) {
    const meta = mode === 'created'
      ? `${article.creator ? `${esc(article.creator)} 创建` : '创建'}<span class="sep">·</span>${esc(article.createdLabel)}`
      : `${article.lastEditor ? `${esc(article.lastEditor)} 编辑` : '编辑'}<span class="sep">·</span>${esc(article.editedLabel)}`;
    return `<button class="feed-row" data-slug="${attr(article.slug)}">
      <div class="row-line">${statusMarkup(article)}${typeMarkup(article)}</div>
      <div class="row-title">${esc(article.title)}</div>
      <div class="row-meta">${meta}</div>
    </button>`;
  }

  function homeSkeleton() {
    return `${homeHeader()}
      <div class="sk-lead">
        <div class="sk sk-line" style="width:32%;height:9px"></div>
        <div class="sk sk-line sk-title" style="width:94%;height:20px;margin-top:14px"></div>
        <div class="sk sk-line" style="width:76%;height:20px"></div>
        <div class="sk sk-line" style="width:52%;height:9px;margin-top:14px"></div>
        <div class="sk sk-line" style="width:38%;height:28px;margin-top:16px"></div>
      </div>
      ${Array.from({ length: 2 }).map(() => `
        <div class="section">
          <div class="sk sk-line" style="width:24%;height:9px"></div>
          ${listSkeleton(3)}
        </div>`).join('')}`;
  }

  function screenHome() {
    if (state.viewState === 'loading') return `<div class="screen">${homeSkeleton()}</div>`;
    if (state.viewState === 'error') {
      return `<div class="screen">${homeHeader()}${errorBlock('站点动态暂时无法加载', '请检查网络连接后重试。')}</div>`;
    }
    const found = D.found[0];
    const lead = D.articles.find((item) => item.title.includes(found.title)) || bySlug('kang');
    const created = D.articles.filter((item) => item.createdAt)
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt)).slice(0, 3);
    const edited = D.articles.slice()
      .sort((a, b) => b.editedAt.localeCompare(a.editedAt)).slice(0, 3);
    return `<div class="screen">
      ${homeHeader()}
      <section class="lead">
        <div class="lead-kicker">最新发现<span class="date">${esc(found.date)}</span></div>
        <h1 class="lead-title">${esc(lead.title)}</h1>
        <p class="lead-note">${esc(found.note)} · ${esc(found.actor)}</p>
        <div class="lead-actions">
          <button class="btn primary" data-slug="${attr(lead.slug)}">阅读词条</button>
          <button class="btn ghost" data-go="community" data-segment="forum">看看社区</button>
        </div>
      </section>

      <section class="section">
        <div class="section-head"><h2>最近创建</h2><button class="more" data-go="explore">全部</button></div>
        ${created.map((item) => homeFeedRow(item, 'created')).join('')}
      </section>

      <section class="section">
        <div class="section-head"><h2>最近编辑</h2><button class="more" data-go="explore">全部</button></div>
        ${edited.map((item) => homeFeedRow(item, 'edited')).join('')}
      </section>

      <section class="section" id="notices">
        <div class="section-head"><h2>全站通告</h2></div>
        ${D.notices.map((notice, index) => `
          <button class="notice-row" data-action="notice" data-index="${index}">
            <span class="date">${esc(notice.date)}</span>
            <span class="text">${esc(notice.title)}</span>
          </button>`).join('')}
      </section>

      <section class="section" id="random">
        <button class="random-row" data-action="random">
          <span class="glyph">${icon('shuffle')}</span>
          <span><strong>随机看看</strong><span>从 ${D.site.articles} 个词条中随机打开一篇</span></span>
        </button>
      </section>

      <div class="stats-line">${D.site.articles} 词条<span class="sep">·</span>${D.site.weekNew} 本周新增<span class="sep">·</span>${D.site.inProgress} 编写中</div>
    </div>`;
  }

  /* ---------- 探索与搜索 ---------- */
  function pageHead(title, text) {
    return `<header class="page-head"><h1>${esc(title)}</h1><p>${esc(text)}</p></header>`;
  }

  function resultRow(article) {
    return `<button class="result-row" data-slug="${attr(article.slug)}">
      <span class="main">
        <span class="row-line">${statusMarkup(article)}${typeMarkup(article)}</span>
        <div class="row-title">${esc(article.title)}</div>
        <div class="meta">
          <span class="row-meta">${esc(article.creator || '—')} 创建<span class="sep">·</span>${esc(article.editedLabel)} 更新</span>
        </div>
      </span>
      <span class="chevron">${icon('chevron')}</span>
    </button>`;
  }

  function filteredArticles() {
    let list = D.articles.slice().sort((a, b) => b.editedAt.localeCompare(a.editedAt));
    if (state.statusFilter !== '全部') list = list.filter((item) => item.status === state.statusFilter);
    if (state.typeFilter !== '全部') list = list.filter((item) => item.type === state.typeFilter);
    return list;
  }

  function statusChips() {
    return ['全部', '发现', '部分发现', '来源不明', '来源确定'].map((value) => `
      <button class="chip ${state.statusFilter === value ? 'active' : ''}" data-filter-status="${value}">${value}</button>`).join('');
  }

  function typeChips() {
    return ['全部', '游戏', '视频', '图像', '音频', '应用'].map((value) => `
      <button class="chip ${state.typeFilter === value ? 'active' : ''}" data-filter-type="${value}">${value}</button>`).join('');
  }

  function exploreSkeleton() {
    return `<div class="screen">
      ${pageHead('探索', '按标题、标签与正文查找词条')}
      <div class="sk sk-line" style="width:100%;height:42px;margin-top:14px"></div>
      <div class="sk sk-line" style="width:70%;height:28px;margin-top:12px"></div>
      <div class="results-head"><span class="sk sk-line" style="width:60px;height:9px"></span></div>
      ${listSkeleton(4)}
    </div>`;
  }

  function screenExplore() {
    if (state.viewState === 'loading') return exploreSkeleton();
    if (state.viewState === 'error') {
      return `<div class="screen">${pageHead('探索', '按标题、标签与正文查找词条')}${errorBlock('探索暂时无法加载', '请检查网络连接后重试。')}</div>`;
    }
    const list = state.viewState === 'empty' ? [] : filteredArticles();
    return `<div class="screen">
      ${pageHead('探索', '按标题、标签与正文查找词条')}
      <button class="search-entry" data-go="search">
        ${icon('search')}<span>搜索词条、标签或别名</span><span class="key">搜索</span>
      </button>
      <div class="chip-row">${statusChips()}</div>
      <div class="chip-row types">${typeChips()}</div>
      <div class="results-head">
        <span>${state.statusFilter === '全部' && state.typeFilter === '全部' ? '全部词条' : '筛选结果'}</span>
        <span class="count">${list.length} 条</span>
      </div>
      ${list.length
        ? list.map(resultRow).join('')
        : emptyBlock('search', '没有符合条件的词条', '试试去掉部分筛选条件。', '<button class="btn primary" data-action="clear-filters">清除筛选</button>')}
    </div>`;
  }

  function searchResults(query) {
    const needle = (query || '').trim().toLowerCase();
    if (!needle) return [];
    return D.articles.filter((article) => {
      const haystack = [article.title, (article.tags || []).join(' '), article.lead, article.plain]
        .join(' ').toLowerCase();
      return haystack.includes(needle);
    });
  }

  function searchToolbar(query) {
    return `<div class="toolbar">
      <button class="icon-btn" data-back aria-label="返回">${icon('back')}</button>
      <div class="search-field">
        ${icon('search')}
        <input id="search-input" value="${attr(query)}" placeholder="搜索词条、标签或正文" autocomplete="off" spellcheck="false">
        <button class="clear" data-action="clear-search" aria-label="清除">${icon('close')}</button>
      </div>
    </div>`;
  }

  function searchSummary(query, count) {
    if (!query.trim()) {
      return `<span>输入关键词搜索</span><span class="count">${D.articles.length} 个词条</span>`;
    }
    return `<span>搜索结果</span><span class="count">${count} 条</span>`;
  }

  function searchPrompt() {
    return emptyBlock('search', '搜索整个站点', '输入标题、标签或正文关键词。搜索结果会标注是否来自已缓存正文。');
  }

  function searchEmpty(query) {
    return emptyBlock(
      'search',
      `没有匹配「${query}」的词条`,
      '试试更短的关键词，或浏览全部词条。',
      '<button class="btn primary" data-action="clear-search">浏览全部</button>'
    );
  }

  function screenSearch() {
    if (state.viewState === 'loading') {
      return `<div class="screen">${searchToolbar(state.q)}<div class="results-head"><span>搜索结果</span></div>${listSkeleton(4)}</div>`;
    }
    if (state.viewState === 'error') {
      return `<div class="screen">${searchToolbar(state.q)}${errorBlock('搜索暂时不可用', '请检查网络连接后重试。')}</div>`;
    }
    const query = state.q;
    const results = query.trim() ? searchResults(query) : [];
    const forceEmpty = state.viewState === 'empty';
    return `<div class="screen">
      ${searchToolbar(query)}
      <div class="results-head" id="search-summary">${searchSummary(query, results.length)}</div>
      <div id="search-results">
        ${!query.trim()
          ? searchPrompt()
          : forceEmpty || !results.length
            ? searchEmpty(query)
            : results.map(resultRow).join('')}
      </div>
    </div>`;
  }

  function updateSearchResults() {
    const summary = document.getElementById('search-summary');
    const list = document.getElementById('search-results');
    if (!summary || !list) return;
    const results = state.q.trim() ? searchResults(state.q) : [];
    summary.innerHTML = searchSummary(state.q, results.length);
    list.innerHTML = !state.q.trim()
      ? searchPrompt()
      : !results.length
        ? searchEmpty(state.q)
        : results.map(resultRow).join('');
  }

  /* ---------- 词条 ---------- */
  function articleToolbar(article) {
    const active = state.favorites.has(article.slug);
    return `<div class="toolbar">
      <button class="icon-btn" data-back aria-label="返回">${icon('back')}</button>
      <span class="toolbar-title">词条</span>
      <span class="spacer"></span>
      <button class="icon-btn ${active ? 'active' : ''}" data-action="favorite" aria-label="收藏">${active ? icon('bookmarkFill') : icon('bookmark')}</button>
      <button class="icon-btn" data-action="article-more" aria-label="更多">${icon('more')}</button>
    </div>`;
  }

  function renderInlines(items, footnoteIndex) {
    return (items || []).map((item) => {
      if (item.t === 'text') {
        let text = esc(item.text);
        if ((item.marks || []).includes('bold')) text = `<strong>${text}</strong>`;
        return text;
      }
      if (item.t === 'link') {
        return `<a href="${attr(item.href)}" target="_blank" rel="noopener noreferrer">${esc(item.text)}</a>`;
      }
      if (item.t === 'fn') {
        return `<sup class="fn-ref"><a href="#fn-${item.index}">${item.index}</a></sup>`;
      }
      if (item.t === 'user') return `<span class="user-ref">${esc(item.name)}</span>`;
      return '';
    }).join('');
  }

  function tableCell(cell) {
    if (cell.length === 1 && cell[0].t === 'text') {
      const value = cell[0].text.trim();
      if (value === '发现') return `<span class="ok">${esc(value)}</span>`;
      if (value === '丢失' || value === '已失效') return `<span class="danger">${esc(value)}</span>`;
      if (value === '存在性待定') return `<span class="warn">${esc(value)}</span>`;
    }
    return renderInlines(cell);
  }

  function renderBlockList(blocks, counter) {
    return blocks.map((block) => {
      if (block.t === 'p') {
        const lead = counter.p === 0 ? ' class="lead-para"' : '';
        counter.p += 1;
        return `<p${lead}>${renderInlines(block.inlines)}</p>`;
      }
      if (block.t === 'h') {
        const id = `sec-${counter.h}`;
        counter.h += 1;
        const tag = block.level && block.level <= 2 ? 'h2' : 'h3';
        return `<${tag} id="${id}">${esc(block.text)}</${tag}>`;
      }
      if (block.t === 'list') {
        const tag = block.ordered ? 'ol' : 'ul';
        const items = block.items.map((item) => `
          <li>${renderInlines(item.inlines)}${item.children && item.children.length ? renderBlockList(item.children, counter) : ''}</li>`).join('');
        return `<${tag}>${items}</${tag}>`;
      }
      if (block.t === 'table') {
        const rows = block.rows.map((row, index) => {
          const cells = row.map((cell) => index === 0
            ? `<th>${renderInlines(cell)}</th>`
            : `<td>${tableCell(cell)}</td>`).join('');
          return `<tr>${cells}</tr>`;
        }).join('');
        const id = `table-${counter.table || 0}`;
        counter.table = (counter.table || 0) + 1;
        return `<div class="table-wrap" id="${id}"><table>${rows}</table></div>`;
      }
      if (block.t === 'records') {
        const headers = block.headers || [];
        const rows = (block.rows || []).map((row) => `<tr>${headers.map((key) => `<td>${esc(row[key] || '')}</td>`).join('')}</tr>`).join('');
        return `<div class="table-wrap"><table><tr>${headers.map((key) => `<th>${esc(key)}</th>`).join('')}</tr>${rows}</table></div>`;
      }
      if (block.t === 'quote') {
        const inner = (block.blocks || []).map((child) => {
          if (child.t === 'p') return `<p>${renderInlines(child.inlines)}</p>`;
          if (child.t === 'h') return `<p class="quote-title"><strong>${esc(child.text)}</strong></p>`;
          if (child.t === 'list') return `<ul>${child.items.map((item) => `<li>${renderInlines(item.inlines)}</li>`).join('')}</ul>`;
          return '';
        }).join('');
        return `<blockquote>${inner}</blockquote>`;
      }
      if (block.t === 'code') return `<pre>${esc(block.text)}</pre>`;
      if (block.t === 'footnotes') {
        const items = block.items.map((item) => {
          const inlines = item.inlines.map((inline) => ({ ...inline }));
          if (inlines[0] && inlines[0].t === 'text') {
            inlines[0].text = inlines[0].text.replace(new RegExp(`^\\s*${item.index}\\s*[.、．]\\s*`), '');
          }
          return `<div class="fn-item" id="fn-${item.index}"><span class="fn-index">${item.index}</span><span>${renderInlines(inlines)}</span></div>`;
        }).join('');
        return `<div class="footnotes">${items}</div>`;
      }
      return '';
    }).join('');
  }

  function articleSkeleton() {
    const widths = [96, 88, 61];
    const bodyWidths = [100, 94, 97, 72, 98, 90, 56];
    return `<div class="screen detail">
      ${articleToolbar({ slug: state.slug })}
      <div class="article-head">
        <div class="sk sk-line" style="width:34%;height:9px"></div>
        ${widths.map((width) => `<div class="sk sk-line sk-title" style="width:${width}%;height:24px;margin-top:${width === 96 ? 14 : 8}px"></div>`).join('')}
        <div style="display:flex;align-items:center;gap:8px;margin-top:15px">
          <div class="sk sk-avatar"></div>
          <div class="sk sk-line" style="width:42%;height:9px;margin:0"></div>
        </div>
      </div>
      <div class="article-body">
        ${bodyWidths.map((width, index) => `<div class="sk sk-line" style="width:${width}%;height:11px;margin-top:${index === 0 ? 18 : 13}px"></div>`).join('')}
        <div class="sk sk-line sk-title" style="width:26%;height:15px;margin-top:30px"></div>
        ${Array.from({ length: 4 }).map(() => `<div class="sk sk-line" style="width:${80 + Math.round(Math.random() * 18)}%;height:11px;margin-top:12px"></div>`).join('')}
      </div>
    </div>`;
  }

  function screenArticle() {
    const article = bySlug(state.slug);
    if (state.viewState === 'loading') return articleSkeleton();
    if (state.viewState === 'error') {
      return `<div class="screen detail">${articleToolbar(article)}${errorBlock('词条暂时无法加载', '请检查网络连接后重试。')}</div>`;
    }
    const counter = { h: 0, p: 0, table: 0 };
    const body = renderBlockList(article.blocks, counter);
    const byline = [
      article.creator ? `${avatar(article.creator, USER_IDS[article.creator])} <span>${esc(article.creator)} 创建</span>` : '',
      article.lastEditor ? `<span>${esc(article.lastEditor)} 最近编辑</span>` : '',
      `<span>${esc(article.editedLabel)}</span>`
    ].filter(Boolean).join('<span class="sep">·</span>');
    return `<div class="screen detail">
      ${articleToolbar(article)}
      <header class="article-head">
        <div class="article-kicker">
          ${statusMarkup(article)}${typeMarkup(article)}
          ${article.revision ? `<span class="rev">修订 ${article.revision}</span>` : ''}
        </div>
        <h1 class="article-title">${esc(article.title)}</h1>
        <div class="byline">${byline}</div>
        <div class="article-actions">
          <button data-action="toc">${icon('toc')}目录</button>
          <button data-go="community" data-segment="forum">${icon('chat')}讨论</button>
          <button data-go="official" data-intent="edit" data-slug="${attr(article.slug)}">${icon('edit')}编辑</button>
        </div>
      </header>
      <div class="article-body">${body}</div>
      <footer class="article-source">
        <span class="label">来源与授权</span>
        <p>本词条文本来自失传媒体中文维基，以 ${D.site.license} 授权；图片、音频等媒体可能另有授权。</p>
        <a class="link" href="${attr(article.url)}" target="_blank" rel="noopener noreferrer">查看原文 ↗</a>
      </footer>
    </div>`;
  }

  /* ---------- 社区 ---------- */
  function activityItems() {
    const items = [];
    D.articles.forEach((article) => {
      if (article.createdAt) {
        items.push({
          kind: '新建', title: article.title,
          meta: article.creator ? `${article.creator} 创建` : '创建',
          at: article.createdAt, slug: article.slug
        });
      }
      if (article.editedAt) {
        items.push({
          kind: '编辑', title: article.title,
          meta: article.lastEditor ? `${article.lastEditor} 编辑` : '编辑',
          at: article.editedAt, slug: article.slug
        });
      }
    });
    D.found.forEach((found) => {
      items.push({
        kind: '发现', title: found.title, meta: `${found.actor} · ${found.note}`,
        at: `${found.at}T00:00:00`
      });
    });
    D.forum.threads.forEach((thread) => {
      items.push({
        kind: '回复', title: thread.title, meta: `${thread.lastAuthor} 回复`,
        at: thread.lastAt, thread: thread.id
      });
    });
    return items.sort((a, b) => b.at.localeCompare(a.at)).slice(0, 14);
  }

  function activityRow(item) {
    const inner = `<span class="kind">${item.kind}</span>
      <span class="main">
        <span class="title">${esc(item.title)}</span>
        <span class="meta">${esc(item.meta)}</span>
      </span>
      <span class="when">${esc(dateOnly(item.at))}</span>`;
    if (item.slug) return `<button class="feed-event" data-slug="${attr(item.slug)}">${inner}</button>`;
    if (item.thread) return `<button class="feed-event" data-thread="${item.thread}">${inner}</button>`;
    return `<div class="feed-event">${inner}</div>`;
  }

  function categoryRow(category) {
    return `<button class="category-row" data-category="${category.id}">
      <span class="main">
        <h3>${esc(category.title)}</h3>
        <p>${esc(category.desc)}</p>
        <span class="meta">
          <span>${category.threads} 主题</span><span>${category.posts} 帖</span>
          ${avatar(category.last, category.avatar, 'sm')}<span class="name">${esc(category.last)}</span>
        </span>
      </span>
      <span class="chevron">${icon('chevron')}</span>
    </button>`;
  }

  function threadRow(thread) {
    return `<button class="thread-row" data-thread="${thread.id}">
      <span class="main">
        <span class="title">${esc(thread.title)}</span>
        <span class="meta">${avatar(thread.author, thread.authorId, 'sm')}<span>${esc(thread.author)}</span><span>·</span><span>${thread.posts} 帖</span></span>
      </span>
      <span class="reply"><strong>${esc(thread.lastAuthor)}</strong>${esc(dateOnly(thread.lastAt))}</span>
    </button>`;
  }

  function forumBody() {
    const recent = D.forum.threads.slice(0, 6);
    return `<div class="forum-actions"><button class="btn quiet" data-go="official" data-intent="new-thread">发新帖 ↗</button></div>
      ${D.forum.groups.map((group) => `
        <div class="group-label">${esc(group.name)}</div>
        ${group.categories.map(categoryRow).join('')}`).join('')}
      <div class="group-label" id="recent-threads">最近主题</div>
      ${recent.map(threadRow).join('')}`;
  }

  function communitySkeleton() {
    return `<div class="screen">
      ${pageHead('社区', '站点动态、论坛板块与近期讨论。')}
      <div class="segmented">
        <button class="active">动态</button><button>论坛</button>
      </div>
      <div class="sk sk-line" style="width:16%;height:9px;margin-top:22px"></div>
      ${Array.from({ length: 3 }).map(() => `
        <div class="sk-row" style="padding:14px 0">
          <div class="sk sk-line sk-title" style="width:44%"></div>
          <div class="sk sk-line" style="width:82%"></div>
          <div class="sk sk-line" style="width:34%"></div>
        </div>`).join('')}
    </div>`;
  }

  function screenCommunity() {
    if (state.viewState === 'loading') return communitySkeleton();
    if (state.viewState === 'error') {
      return `<div class="screen">${pageHead('社区', '站点动态、论坛板块与近期讨论。')}${errorBlock('社区暂时无法加载', '请检查网络连接后重试。')}</div>`;
    }
    const isForum = state.segment === 'forum';
    return `<div class="screen">
      ${pageHead('社区', '站点动态、论坛板块与近期讨论。')}
      <div class="segmented">
        <button class="${!isForum ? 'active' : ''}" data-seg="activity">动态</button>
        <button class="${isForum ? 'active' : ''}" data-seg="forum">论坛</button>
      </div>
      <div class="segment-body">
        ${isForum ? forumBody() : activityItems().map(activityRow).join('')}
      </div>
    </div>`;
  }

  function screenCategory() {
    const category = categoryById(state.categoryId);
    if (!category) return `<div class="screen detail">${errorBlock('板块不存在', '该板块可能已被移动或删除。')}</div>`;
    if (state.viewState === 'loading') {
      return `<div class="screen detail">
        <div class="toolbar"><button class="icon-btn" data-back>${icon('back')}</button><span class="toolbar-title">板块</span></div>
        <div class="category-head"><div class="sk sk-line sk-title" style="width:64%;height:20px"></div><div class="sk sk-line" style="width:88%;height:10px;margin-top:12px"></div></div>
        ${listSkeleton(4)}
      </div>`;
    }
    if (state.viewState === 'error') {
      return `<div class="screen detail">
        <div class="toolbar"><button class="icon-btn" data-back>${icon('back')}</button><span class="toolbar-title">板块</span></div>
        ${errorBlock('板块暂时无法加载', '请检查网络连接后重试。')}
      </div>`;
    }
    const threads = D.forum.threads.filter((thread) => thread.categoryId === category.id);
    return `<div class="screen detail">
      <div class="toolbar">
        <button class="icon-btn" data-back aria-label="返回">${icon('back')}</button>
        <span class="toolbar-title">板块</span>
        <span class="spacer"></span>
        <button class="btn quiet" data-go="official" data-intent="new-thread">发新帖</button>
      </div>
      <header class="category-head">
        <h1>${esc(category.title)}</h1>
        <p>${esc(category.desc)}</p>
        <div class="meta">${category.threads} 主题 · ${category.posts} 帖</div>
      </header>
      ${threads.length
        ? threads.map(threadRow).join('')
        : emptyBlock('chat', '该板块的主题尚未纳入样本', '本轮原型只收录了「代码及维基使用求助」的公开主题列表。', '<button class="btn ghost" data-back>返回论坛</button>')}
    </div>`;
  }

  function threadToolbar(thread) {
    return `<div class="toolbar">
      <button class="icon-btn" data-back aria-label="返回">${icon('back')}</button>
      <span class="toolbar-title">主题</span>
      <span class="spacer"></span>
      <button class="icon-btn" data-action="thread-more" aria-label="更多">${icon('more')}</button>
    </div>`;
  }

  function screenThread() {
    const thread = threadById(state.threadId);
    if (!thread) {
      return `<div class="screen detail">${threadToolbar(null)}${errorBlock('主题不存在', '该主题可能已被移动或删除。')}</div>`;
    }
    if (state.viewState === 'loading') {
      return `<div class="screen detail thread">
        ${threadToolbar(thread)}
        <div class="thread-head">
          <div class="sk sk-line" style="width:30%;height:9px"></div>
          <div class="sk sk-line sk-title" style="width:92%;height:20px;margin-top:12px"></div>
          <div class="sk sk-line sk-title" style="width:64%;height:20px"></div>
          <div class="sk sk-line" style="width:48%;height:10px;margin-top:12px"></div>
        </div>
        <div class="posts">
          ${Array.from({ length: 2 }).map(() => `
            <div class="post">
              <div class="post-head">
                <div class="sk sk-avatar" style="width:32px;height:32px;flex:0 0 32px"></div>
                <div style="flex:1">
                  <div class="sk sk-line" style="width:26%;height:10px;margin:0"></div>
                  <div class="sk sk-line" style="width:18%;height:8px;margin-top:6px"></div>
                </div>
              </div>
              <div class="sk sk-line" style="width:96%;height:10px;margin-top:14px"></div>
              <div class="sk sk-line" style="width:88%;height:10px"></div>
              <div class="sk sk-line" style="width:64%;height:10px"></div>
            </div>`).join('')}
        </div>
      </div>`;
    }
    if (state.viewState === 'error') {
      return `<div class="screen detail thread">${threadToolbar(thread)}${errorBlock('主题暂时无法加载', '请检查网络连接后重试。')}</div>`;
    }
    const category = categoryById(thread.categoryId);
    const posts = thread.id === D.forum.postsThreadId ? D.forum.posts : [];
    return `<div class="screen detail thread">
      ${threadToolbar(thread)}
      <header class="thread-head">
        <div class="breadcrumb">${esc(category ? category.title : '论坛')}</div>
        <h1 class="thread-title">${esc(thread.title)}</h1>
        <div class="thread-meta">
          ${avatar(thread.author, thread.authorId, 'sm')}<span>${esc(thread.author)}</span>
          <span>·</span><span>${esc(dateOnly(thread.startedAt))}</span>
          <span>·</span><span>${thread.posts} 帖</span>
        </div>
      </header>
      ${posts.length ? `
        <div class="posts">
          ${posts.map((post, index) => `
            <article class="post">
              <div class="post-head">
                ${avatar(post.author, post.avatar, 'md')}
                <div><div class="who">${esc(post.author)}</div><div class="when">${esc(post.time)}</div></div>
              </div>
              ${post.title && index > 0 ? `<h2 class="post-title">${esc(post.title)}</h2>` : ''}
              <div class="post-body"><p>${nl2br(post.body)}</p>${post.quote ? `<blockquote>${esc(post.quote)}</blockquote>` : ''}</div>
              ${post.note ? `<div class="post-note">${esc(post.note)}</div>` : ''}
              <div class="post-foot"><button data-go="official" data-intent="reply">回复</button></div>
            </article>`).join('')}
        </div>
        <div class="thread-end">已显示该主题的全部 ${posts.length} 篇帖子</div>` : emptyBlock(
          'chat', '该主题的帖子尚未纳入样本', '本轮原型只收录了「Wikit搜索的问题」的完整公开帖子。', '<button class="btn ghost" data-back>返回板块</button>'
        )}
      <div class="reply-bar">
        <button class="btn primary" data-go="official" data-intent="reply">在官方网页回复</button>
        <p>应用内只读，回复在 Wikidot 官方页面完成</p>
      </div>
    </div>`;
  }

  /* ---------- 收藏 ---------- */
  function screenFavorites() {
    const items = D.articles.filter((article) => state.favorites.has(article.slug));
    return `<div class="screen">
      ${pageHead('收藏', '保存在本机，不会上传。')}
      ${items.length ? items.map((article) => `
        <div class="fav-row">
          <button class="main" data-slug="${attr(article.slug)}">
            <span class="row-line">${statusMarkup(article)}${typeMarkup(article)}</span>
            <span class="row-title">${esc(article.title)}</span>
            <span class="row-meta">${esc(article.editedLabel)} 更新</span>
          </button>
          <button class="icon-btn" data-remove-fav="${attr(article.slug)}" aria-label="取消收藏">${icon('bookmarkFill')}</button>
        </div>`).join('') : emptyBlock(
        'bookmark', '还没有收藏', '在词条页点击书签，收藏会保存在本机。',
        '<button class="btn primary" data-go="explore">去探索</button>'
      )}
    </div>`;
  }

  /* ---------- 我的与设置 ---------- */
  function screenMe() {
    const themeLabel = state.theme === 'dark' ? '深色' : '浅色';
    return `<div class="screen">
      <div class="me-head">
        <h1>我的</h1>
        <button class="icon-btn" data-go="settings" aria-label="设置">${icon('settings')}</button>
      </div>
      <section class="account-block">
        <div class="account-line"><span class="status-dot"></span>未登录</div>
        <p>登录、编辑与回复都在 Wikidot 官方页面完成；应用不读取浏览器 Cookie。</p>
        <div class="account-actions">
          <button class="btn primary" data-go="official" data-intent="login">打开官方登录</button>
          <button class="link" data-action="session-info">官方网页会话说明</button>
        </div>
      </section>

      <section class="menu-section">
        <div class="menu-label">阅读</div>
        <button class="menu-row" data-go="favorites"><span class="label">收藏</span><span class="value">${state.favorites.size}</span><span class="chevron">${icon('chevron')}</span></button>
        <button class="menu-row" data-action="history"><span class="label">阅读历史</span><span class="chevron">${icon('chevron')}</span></button>
        <button class="menu-row" data-action="cache"><span class="label">离线缓存</span><span class="chevron">${icon('chevron')}</span></button>
      </section>

      <section class="menu-section">
        <div class="menu-label">偏好</div>
        <button class="menu-row" data-go="settings"><span class="label">阅读排版</span><span class="value">${FONT_LABELS[state.fontScale]}</span><span class="chevron">${icon('chevron')}</span></button>
        <button class="menu-row" data-go="settings"><span class="label">外观</span><span class="value">${themeLabel}</span><span class="chevron">${icon('chevron')}</span></button>
      </section>

      <section class="menu-section">
        <div class="menu-label">社区</div>
        <button class="menu-row" data-go="community" data-segment="forum"><span class="label">论坛与讨论</span><span class="chevron">${icon('chevron')}</span></button>
        <button class="menu-row" data-go="official"><span class="label">官方网页协作</span><span class="chevron">${icon('chevron')}</span></button>
        <button class="menu-row" data-action="rules"><span class="label">站规与联系站务</span><span class="chevron">${icon('chevron')}</span></button>
      </section>

      <div class="me-footer">LMWiki CN · 非官方客户端<br>内容来自 Wikidot，文本以 ${D.site.license} 授权</div>
    </div>`;
  }

  function screenSettings() {
    const mode = state.themeMode;
    const themeOptions = [['system', '跟随系统'], ['light', '浅色'], ['dark', '深色']];
    const fonts = FONT_LABELS.map((label, index) => [String(index), label]);
    return `<div class="screen detail">
      <div class="toolbar">
        <button class="icon-btn" data-back aria-label="返回">${icon('back')}</button>
        <span class="toolbar-title">设置</span>
      </div>

      <section class="settings-group">
        <div class="menu-label">外观</div>
        <div class="settings-row">
          <div class="top"><span class="label">主题</span><span class="value">${mode === 'system' ? '跟随系统' : mode === 'dark' ? '深色' : '浅色'}</span></div>
          <div class="seg-control">
            ${themeOptions.map(([value, label]) => `<button class="${mode === value ? 'active' : ''}" data-theme-mode="${value}">${label}</button>`).join('')}
          </div>
        </div>
        <div class="settings-row">
          <div class="top"><span class="label">正文字号</span><span class="value">${FONT_LABELS[state.fontScale]}</span></div>
          <div class="seg-control">
            ${fonts.map(([value, label]) => `<button class="${String(state.fontScale) === value ? 'active' : ''}" data-font-size="${value}">${label}</button>`).join('')}
          </div>
        </div>
      </section>

      <section class="settings-group">
        <div class="menu-label">社区与账号</div>
        <button class="menu-row" data-go="official"><span class="label">官方网页会话</span><span class="value">未登录</span><span class="chevron">${icon('chevron')}</span></button>
        <button class="menu-row" data-action="privacy"><span class="label">隐私与数据</span><span class="chevron">${icon('chevron')}</span></button>
        <button class="menu-row" data-action="rules"><span class="label">站规与联系站务</span><span class="chevron">${icon('chevron')}</span></button>
      </section>

      <section class="settings-group">
        <div class="menu-label">关于</div>
        <div class="menu-row"><span class="label">版本</span><span class="value">0.1.0</span></div>
        <div class="menu-row"><span class="label">内容授权</span><span class="value">${D.site.license}</span></div>
        <div class="menu-row"><span class="label">官方域名</span><span class="value">lostmedia.wikidot.com</span></div>
      </section>

      <div class="about-block">
        <strong>非官方客户端</strong>
        <p>LMWiki CN 是社区第三方客户端，不代表 Wikidot 或失传媒体中文维基官方。所有词条、论坛与账号数据均来自 Wikidot 公开页面。</p>
      </div>
    </div>`;
  }

  /* ---------- 用户与官方 ---------- */
  function profileToolbar() {
    return `<div class="toolbar">
      <button class="icon-btn" data-back aria-label="返回">${icon('back')}</button>
      <span class="toolbar-title">用户</span>
    </div>`;
  }

  function screenProfile() {
    const user = D.user;
    if (state.viewState === 'loading') {
      return `<div class="screen detail">
        ${profileToolbar()}
        <div class="profile-head">
          <div class="profile-top">
            <div class="sk sk-circle" style="width:72px;height:72px;flex:0 0 72px"></div>
            <div style="flex:1"><div class="sk sk-line sk-title" style="width:46%;height:22px"></div><div class="sk sk-line" style="width:30%;height:9px"></div></div>
          </div>
          <div class="sk sk-line" style="width:70%;height:10px;margin-top:16px"></div>
        </div>
      </div>`;
    }
    if (state.viewState === 'error') {
      return `<div class="screen detail">${profileToolbar()}${errorBlock('用户资料暂时无法加载', '请检查网络连接后重试。')}</div>`;
    }
    const recent = D.forum.threads.filter((thread) => thread.lastAuthor === user.name && thread.id === D.forum.postsThreadId).slice(0, 1);
    const recentCategory = recent.length ? categoryById(recent[0].categoryId) : null;
    return `<div class="screen detail">
      ${profileToolbar()}
      <header class="profile-head">
        <div class="profile-top">
          ${avatar(user.name, user.id, 'lg')}
          <div>
            <h1 class="profile-name">${esc(user.name)}</h1>
          </div>
        </div>
        <div class="profile-dates">
          Wikidot 注册于 ${esc(user.registered)}
        </div>
        <div class="profile-actions">
          <a class="btn ghost" href="${attr(user.home)}" target="_blank" rel="noopener noreferrer">${icon('external')}查看 Wikidot 主页</a>
        </div>
      </header>
      ${recent.length ? `<section class="section">
        <div class="section-head"><h2>近期公开讨论</h2></div>
        <button class="feed-row" data-thread="${recent[0].id}">
          <div class="row-title">${esc(recent[0].title)}</div>
          <div class="row-meta">在「${esc(recentCategory ? recentCategory.title : '论坛')}」回复<span class="sep">·</span>${esc(dateOnly(recent[0].lastAt))}</div>
        </button>
      </section>` : ''}
    </div>`;
  }

  function officialCopy() {
    const intent = state.intent;
    if (intent === 'edit') {
      return {
        title: '官方网页编辑',
        text: '编辑与保存都在 Wikidot 官方页面完成。应用不提供保存按钮，也不会代替你提交。',
        action: '打开官方编辑页'
      };
    }
    if (intent === 'reply') {
      return {
        title: '在官方网页回复',
        text: '回复在 Wikidot 官方页面完成；应用内保持只读，不代你提交。',
        action: '打开官方回复页'
      };
    }
    if (intent === 'new-thread') {
      return {
        title: '在官方网页发帖',
        text: '发新帖在 Wikidot 官方页面完成；应用不调用未公开接口。',
        action: '打开官方发帖页'
      };
    }
    if (intent === 'edit-thread') {
      return {
        title: '官方网页编辑主题',
        text: '主题编辑在 Wikidot 官方页面完成；应用不代你提交。',
        action: '打开官方编辑页'
      };
    }
    if (intent === 'source') {
      return {
        title: '官方原文',
        text: '词条原文与完整修订记录在 Wikidot 官方页面。',
        action: '打开官方页面'
      };
    }
    return {
      title: '官方网页登录',
      text: '登录在 Wikidot 官方页面完成；应用不会读取或保存你的密码与 Cookie。',
      action: '打开官方登录页'
    };
  }

  function screenOfficial() {
    const copy = officialCopy();
    const article = state.intent === 'edit' ? bySlug(state.slug) : null;
    return `<div class="screen detail">
      <div class="toolbar">
        <button class="icon-btn" data-back aria-label="返回">${icon('back')}</button>
        <span class="toolbar-title">官方网页</span>
      </div>
      <header class="official-head">
        <h1>${esc(copy.title)}</h1>
        <p>${esc(copy.text)}</p>
        <div class="session-line"><span class="dot"></span>未登录 · 官方网页会话</div>
      </header>

      <div class="menu-label" style="margin-top:22px">允许的官方域名</div>
      <div class="domain-list">
        ${D.official.domains.map((domain) => `<div class="domain-row">${icon('lock')}${esc(domain)}</div>`).join('')}
      </div>

      <ul class="security-list">
        <li>只打开 HTTPS 官方页面，地址栏显示真实域名。</li>
        <li>不读取浏览器 Cookie，不注入脚本，不代替你提交。</li>
        <li>官方页面中的登录状态不会显示为应用原生登录。</li>
      </ul>

      <div class="official-actions">
        <button class="btn primary" data-action="official-open">${esc(copy.action)}</button>
        <button class="btn ghost" data-action="session-info">了解会话边界</button>
      </div>

      ${article ? `<div class="about-block"><strong>当前词条</strong><p>${esc(article.title)}</p></div>` : ''}
    </div>`;
  }

  /* ---------- 弹层内容 ---------- */
  function openSheet(html) {
    sheetEl.innerHTML = `<div class="sheet-handle"></div>${html}`;
    sheetLayer.hidden = false;
  }

  function closeSheet() {
    sheetLayer.hidden = true;
  }

  let toastTimer = null;
  function toast(text) {
    if (!toastEl) return;
    toastEl.textContent = text;
    toastEl.hidden = false;
    requestAnimationFrame(() => toastEl.classList.add('show'));
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => {
      toastEl.classList.remove('show');
      setTimeout(() => { toastEl.hidden = true; }, 220);
    }, 1700);
  }

  function noticeSheet(index) {
    const notice = D.notices[index];
    if (!notice) return;
    openSheet(`<h2>${esc(notice.title)}</h2>
      <p class="sheet-sub">${esc(notice.author)} · ${esc(notice.date)}</p>
      <div class="sheet-body"><p>通告全文在失传媒体中文维基官方站点发布。</p></div>
      <div class="sheet-actions">
        <a class="btn primary" href="${attr(D.site.source)}" target="_blank" rel="noopener noreferrer">打开官方站点</a>
        <button class="btn ghost" data-close-sheet>关闭</button>
      </div>`);
  }

  function tocSheet() {
    const article = bySlug(state.slug);
    const headings = article.blocks.filter((block) => block.t === 'h');
    if (!headings.length) return;
    openSheet(`<h2>目录</h2><p class="sheet-sub">${esc(article.title)}</p>
      <div class="sheet-list">
        ${headings.map((heading, index) => `<button class="sheet-item" data-action="toc-target" data-toc-target="sec-${index}">${esc(heading.text)}</button>`).join('')}
      </div>`);
  }

  function articleMoreSheet() {
    const article = bySlug(state.slug);
    openSheet(`<h2>词条操作</h2><p class="sheet-sub">${esc(article.title)}</p>
      <div class="sheet-list">
        <a class="sheet-item" href="${attr(article.url)}" target="_blank" rel="noopener noreferrer">查看官方原文<span class="meta">wikidot.com</span></a>
        <button class="sheet-item" data-go="official" data-intent="source" data-slug="${attr(article.slug)}">官方网页会话<span class="meta">官方页面</span></button>
      </div>`);
  }

  function threadMoreSheet() {
    openSheet(`<h2>主题操作</h2>
      <div class="sheet-list">
        <button class="sheet-item" data-go="official" data-intent="edit-thread">在官方网页编辑主题</button>
        <button class="sheet-item" data-go="official" data-intent="new-thread">在官方网页发新帖</button>
      </div>`);
  }

  function sessionSheet() {
    openSheet(`<h2>官方网页会话</h2><p class="sheet-sub">不是应用原生登录</p>
      <div class="sheet-body">
        <p>登录、编辑、回复与发帖都在 Wikidot 官方页面完成。应用只负责打开受控的官方页面，不读取 Cookie，也不代替你提交。</p>
        <p>因此，官方页面中的登录状态不会显示为应用内账号，也不会用于绕过内容分级。</p>
      </div>
      <div class="sheet-actions"><button class="btn primary" data-close-sheet>知道了</button></div>`);
  }

  function privacySheet() {
    openSheet(`<h2>隐私与数据</h2><p class="sheet-sub">公开资料与本地数据</p>
      <div class="sheet-body">
        <p>公开用户资料只展示用户名、官方头像、注册与加入时间、公开简介；不保存真实姓名、联系方式或位置，也不建立用户画像。</p>
        <p>登录与写入都在 Wikidot 官方页面完成；应用不读取浏览器 Cookie，不保存你的密码。</p>
        <p>收藏、阅读历史与本地草稿只保存在本机。</p>
      </div>
      <div class="sheet-actions"><button class="btn primary" data-close-sheet>知道了</button></div>`);
  }

  function rulesSheet() {
    openSheet(`<h2>站规与联系站务</h2><p class="sheet-sub">失传媒体中文维基</p>
      <div class="sheet-body"><p>站规、编辑规范与站务联系方式以官方站点为准。</p></div>
      <div class="sheet-actions">
        <a class="btn primary" href="${attr(D.site.source)}" target="_blank" rel="noopener noreferrer">打开官方站点</a>
        <button class="btn ghost" data-close-sheet>关闭</button>
      </div>`);
  }

  function historySheet() {
    openSheet(`<h2>阅读历史</h2>
      <div class="sheet-body"><p>阅读历史只保存在本机，目前还没有记录。</p></div>
      <div class="sheet-actions">
        <button class="btn primary" data-go="explore">去探索</button>
        <button class="btn ghost" data-close-sheet>关闭</button>
      </div>`);
  }

  function cacheSheet() {
    openSheet(`<h2>离线缓存</h2>
      <div class="sheet-body"><p>还没有缓存的词条。打开词条后可按需缓存，用于离线阅读。</p></div>
      <div class="sheet-actions">
        <button class="btn primary" data-go="explore">去探索</button>
        <button class="btn ghost" data-close-sheet>关闭</button>
      </div>`);
  }

  /* ---------- 动作 ---------- */
  function handleAction(action, element) {
    if (action === 'favorite') {
      const slug = state.slug;
      const active = state.favorites.has(slug);
      if (active) state.favorites.delete(slug); else state.favorites.add(slug);
      const button = document.querySelector('[data-action="favorite"]');
      if (button) {
        button.classList.toggle('active', !active);
        button.innerHTML = !active ? icon('bookmarkFill') : icon('bookmark');
      }
      toast(active ? '已取消收藏' : '已收藏');
      return;
    }
    if (action === 'article-more') { articleMoreSheet(); return; }
    if (action === 'thread-more') { threadMoreSheet(); return; }
    if (action === 'toc') { tocSheet(); return; }
    if (action === 'random') {
      const item = D.articles[Math.floor(Math.random() * D.articles.length)];
      go('article', { slug: item.slug });
      return;
    }
    if (action === 'notice') { noticeSheet(Number(element.dataset.index)); return; }
    if (action === 'session-info') { sessionSheet(); return; }
    if (action === 'privacy') { privacySheet(); return; }
    if (action === 'rules') { rulesSheet(); return; }
    if (action === 'history') { historySheet(); return; }
    if (action === 'cache') { cacheSheet(); return; }
    if (action === 'official-open') {
      toast('正式客户端会在受控容器中打开官方页面');
      return;
    }
    if (action === 'clear-search') {
      state.q = '';
      const input = document.getElementById('search-input');
      if (input) { input.value = ''; input.focus(); }
      updateSearchResults();
      return;
    }
    if (action === 'clear-filters') {
      state.statusFilter = '全部';
      state.typeFilter = '全部';
      render();
      return;
    }
    if (action === 'retry') {
      state.viewState = 'normal';
      render();
      return;
    }
    if (action === 'toc-target') {
      const target = element.dataset.tocTarget;
      closeSheet();
      const heading = document.getElementById(target);
      if (heading) heading.scrollIntoView({ behavior: 'smooth', block: 'start' });
      return;
    }
    if (action === 'remove-fav') {
      state.favorites.delete(element.dataset.removeFav);
      render();
      toast('已取消收藏');
    }
  }

  function setThemeMode(mode) {
    state.themeMode = mode;
    if (mode === 'system') {
      state.theme = window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
    } else {
      state.theme = mode;
    }
    render();
  }

  /* ---------- 事件 ---------- */
  document.addEventListener('click', (event) => {
    if (event.target.closest('[data-close-sheet]')) { closeSheet(); return; }

    const devScreen = event.target.closest('[data-dev-screen]');
    if (devScreen) {
      state.stack = [];
      state.screen = devScreen.dataset.devScreen;
      state.viewState = 'normal';
      if (devScreen.dataset.devSegment) state.segment = devScreen.dataset.devSegment;
      render();
      return;
    }
    if (event.target.closest('[data-dev-theme]')) {
      state.theme = state.theme === 'dark' ? 'light' : 'dark';
      state.themeMode = state.theme;
      render();
      return;
    }
    if (event.target.closest('[data-dev-state]')) {
      const order = ['normal', 'loading', 'error', 'empty'];
      state.viewState = order[(order.indexOf(state.viewState) + 1) % order.length];
      render();
      return;
    }

    const tab = event.target.closest('[data-tab]');
    if (tab) {
      state.stack = [];
      state.screen = tab.dataset.tab;
      state.viewState = 'normal';
      if (state.screen === 'community') state.segment = 'activity';
      render();
      return;
    }

    if (event.target.closest('[data-back]')) { back(); return; }

    const goElement = event.target.closest('[data-go]');
    if (goElement) {
      closeSheet();
      const patch = {};
      if (goElement.dataset.segment) patch.segment = goElement.dataset.segment;
      if (goElement.dataset.intent) patch.intent = goElement.dataset.intent;
      if (goElement.dataset.slug) patch.slug = goElement.dataset.slug;
      if (goElement.dataset.thread) patch.threadId = goElement.dataset.thread;
      go(goElement.dataset.go, patch);
      return;
    }

    const slug = event.target.closest('[data-slug]');
    if (slug) { go('article', { slug: slug.dataset.slug, intent: '' }); return; }

    const thread = event.target.closest('[data-thread]');
    if (thread) { go('thread', { threadId: thread.dataset.thread, intent: '' }); return; }

    const category = event.target.closest('[data-category]');
    if (category) { go('category', { categoryId: category.dataset.category }); return; }

    const segment = event.target.closest('[data-seg]');
    if (segment) { state.segment = segment.dataset.seg; render(); return; }

    const statusFilter = event.target.closest('[data-filter-status]');
    if (statusFilter) { state.statusFilter = statusFilter.dataset.filterStatus; render(); return; }

    const typeFilter = event.target.closest('[data-filter-type]');
    if (typeFilter) { state.typeFilter = typeFilter.dataset.filterType; render(); return; }

    const themeMode = event.target.closest('[data-theme-mode]');
    if (themeMode) { setThemeMode(themeMode.dataset.themeMode); return; }

    const fontSize = event.target.closest('[data-font-size]');
    if (fontSize) { state.fontScale = Number(fontSize.dataset.fontSize); render(); return; }

    const removeFav = event.target.closest('[data-remove-fav]');
    if (removeFav) {
      state.favorites.delete(removeFav.dataset.removeFav);
      render();
      toast('已取消收藏');
      return;
    }

    const action = event.target.closest('[data-action]');
    if (action) { handleAction(action.dataset.action, action); }
  });

  document.addEventListener('keydown', (event) => {
    if (event.key === 'Escape') closeSheet();
  });

  const SCREENS = {
    home: screenHome,
    explore: screenExplore,
    search: screenSearch,
    article: screenArticle,
    community: screenCommunity,
    category: screenCategory,
    thread: screenThread,
    favorites: screenFavorites,
    me: screenMe,
    settings: screenSettings,
    official: screenOfficial,
    profile: screenProfile
  };

  render();

  if (location.hash) {
    const target = document.querySelector(location.hash);
    if (target) {
      requestAnimationFrame(() => {
        const scroller = document.getElementById('app');
        const offset = target.getBoundingClientRect().top - scroller.getBoundingClientRect().top;
        scroller.scrollTop += offset - 8;
      });
    }
  }

  if (params.get('sheet') === 'toc' && state.screen === 'article') tocSheet();
  if (params.get('sheet') === 'session') sessionSheet();
  if (params.get('sheet') === 'privacy') privacySheet();
})();
