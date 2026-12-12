/* Phase 5.1 高保真原型渲染。三种方向共享内容，布局与视觉语言不同。 */
(function () {
  const D = window.LM_DATA;
  const params = new URLSearchParams(location.search);
  const direction = (window.DIRECTION || params.get('dir') || 'a').toLowerCase();
  let screen = params.get('screen') || 'home';
  let theme = params.get('theme') || 'light';
  let state = params.get('state') || 'normal';

  document.body.dataset.dir = direction;
  document.body.classList.toggle('dark', theme === 'dark');
  if (params.get('chrome') === '0') document.body.classList.add('screenshot');

  const app = document.getElementById('app');
  const tabbar = document.getElementById('tabbar');

  const e = (value) => String(value).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  function avatar(id, name, size) {
    const initial = (name || '?').trim().charAt(0).toUpperCase();
    return `<span class="avatar ${size || ''}"><span class="initial">${e(initial)}</span><img src="https://www.wikidot.com/avatar.php?userid=${id}&size=small" alt="" loading="lazy" onerror="this.remove()"></span>`;
  }

  function badge(text, kind) {
    return `<span class="badge ${kind || ''}">${e(text)}</span>`;
  }

  function statusBadge(status) {
    const kind = status === '发现' || status === '来源确定' ? 'ok'
      : status === '部分发现' ? 'partial'
      : status === '丢失' ? 'lost'
      : 'unknown';
    return badge(status, kind);
  }

  function articleRow(a, index) {
    return `<a class="article-row" data-go="article" data-slug="${a.slug}">
      <span class="row-index">${String(index + 1).padStart(2, '0')}</span>
      <span class="row-main">
        <span class="row-title">${e(a.title)}</span>
        <span class="row-meta">${statusBadge(a.status)} ${badge(a.type)} <span>${e(a.year)}</span></span>
      </span>
      <span class="row-arrow">→</span>
    </a>`;
  }

  function foundRow(item) {
    return `<div class="found-row">
      <span class="found-dot"></span>
      <span class="found-main"><span class="found-title">${e(item.title)}</span>
      <span class="found-meta">${e(item.note)} · ${e(item.actor)} · ${e(item.date)}</span></span>
    </div>`;
  }

  function noticeRow(n) {
    return `<div class="notice-row">
      <span class="notice-title">${e(n.title)}</span>
      <span class="notice-meta">${e(n.author)} · ${e(n.date)}</span>
    </div>`;
  }

  function skeleton(rows) {
    return `<div class="skeleton-wrap">${Array.from({ length: rows || 4 }, () => '<div class="skeleton"></div>').join('')}</div>`;
  }

  function errorBox() {
    return `<div class="error-box">
      <div class="error-icon">!</div>
      <h3>暂时无法加载</h3>
      <p>请检查网络后重试，或稍后再来。</p>
      <button class="primary" data-retry>重试</button>
    </div>`;
  }

  function searchBar(placeholder) {
    return `<div class="searchbar"><span class="search-icon">⌕</span><span class="search-placeholder">${e(placeholder || '搜索词条、标签或别名')}</span><span class="search-key">搜索</span></div>`;
  }

  function screenHome() {
    return `<div class="screen home">
      <header class="home-head">
        <div class="brand-line"><span class="brand-mark">LM</span><span class="brand-name">${e(D.appName)}</span><span class="brand-sub">档案与社区</span></div>
        ${searchBar('搜索失传媒体')}
      </header>
      <section class="hero">
        <div class="hero-kicker">最新发现 · ${e(D.found[0].date)}</div>
        <h1 class="hero-title">${e(D.found[0].title)}</h1>
        <p class="hero-note">${e(D.found[0].note)} · 由 ${e(D.found[0].actor)} 记录</p>
        <div class="hero-actions"><button class="primary" data-go="article">打开词条</button><button class="ghost" data-go="forum">看看讨论</button></div>
        <div class="hero-plate"><span>媒体档案</span><strong>${e(D.found[0].title)}</strong><em>原站图片未在原型中加载</em></div>
      </section>
      <section class="block">
        <div class="block-head"><h2>最新发现</h2><span class="block-note">4 条新记录</span></div>
        ${D.found.map(foundRow).join('')}
      </section>
      <section class="block">
        <div class="block-head"><h2>最近创建</h2><span class="block-note">全部词条</span></div>
        ${D.articles.map(articleRow).join('')}
      </section>
      <section class="block">
        <div class="block-head"><h2>全站通告</h2><span class="block-note">2 条</span></div>
        ${D.notices.map(noticeRow).join('')}
      </section>
      <section class="stats-strip">
        <div><strong>1315</strong><span>词条</span></div>
        <div><strong>8</strong><span>本周新增</span></div>
        <div><strong>9</strong><span>编写中</span></div>
      </section>
    </div>`;
  }

  function screenExplore() {
    return `<div class="screen explore">
      <header class="sub-head"><h1>探索</h1><p>搜索标题、标签与已缓存正文。</p></header>
      ${searchBar('例如：Phigros、丢失、游戏')}
      <div class="filter-row">
        <button class="chip active">全部</button><button class="chip">发现</button><button class="chip">部分发现</button><button class="chip">丢失</button><button class="chip">来源不明</button>
      </div>
      <div class="filter-row secondary">
        <button class="chip">游戏</button><button class="chip">视频</button><button class="chip">图像</button><button class="chip">音频</button>
      </div>
      <div class="result-head"><span>搜索结果</span><span>共 5 条 · 标题/标签/已缓存正文</span></div>
      ${state === 'loading' ? skeleton(5) : state === 'error' ? errorBox() : state === 'empty' ? `<div class="empty"><h3>没有匹配的词条</h3><p>试试更短的关键词，或去掉筛选条件。</p></div>` : `<div class="results">${D.articles.map((a, i) => articleRow(a, i)).join('')}</div>`}
    </div>`;
  }

  function articleBody() {
    return `<div class="article-body">
      <p class="lead">${e(D.articles[0].lead)}</p>
      <h2>版本差异</h2>
      <p>词条按时间整理了已确认的版本记录。不同来源的安装包、界面截图与曲目列表存在差异，部分内容仍待进一步核对。</p>
      <div class="media-plate"><span class="media-label">档案图像</span><strong>版本界面记录</strong><em>原站图片未在原型中加载；正式客户端按需加载并保留图注。</em></div>
      <figure><div class="figure-caption">图 1 · 版本记录的排版示例（非真实截图）</div></figure>
      <h2>已知线索</h2>
      <ul><li>早期版本在社区的传播范围有限。</li><li>部分曲目在后续版本中被替换。</li><li>相关讨论集中在论坛「进展 · 发现」板块。</li></ul>
      <blockquote>“先保存，再加标签”，这是本站编辑词条时常用的顺序。</blockquote>
      <h2>脚注</h2>
      <ol class="footnotes"><li>词条内的版本信息以原站编辑记录为准。</li><li>论坛讨论仅代表参与者个人观点。</li></ol>
    </div>`;
  }

  function screenArticle() {
    const a = D.articles[0];
    return `<div class="screen article">
      <div class="article-toolbar"><button class="icon-btn" data-go="home">←</button><span class="toolbar-label">词条</span><span class="toolbar-spacer"></span><button class="icon-btn">☆</button><button class="icon-btn">↗</button></div>
      ${state === 'loading' ? skeleton(6) : state === 'error' ? errorBox() : `
      <header class="article-head">
        <div class="article-kicker">${badge(a.type)} ${statusBadge(a.status)} <span>${e(a.year)}</span></div>
        <h1 class="article-title">${e(a.title)}</h1>
        <div class="byline">${avatar(a.authorId, a.author)} <span>由 ${e(a.author)} 创建</span><span class="dot">·</span><span>${e(a.date)} 最近编辑</span></div>
        <div class="article-actions"><button class="pill">目录</button><button class="pill">讨论 3</button><button class="pill">编辑</button><button class="pill">本地草稿</button></div>
      </header>
      ${articleBody()}
      <footer class="article-source"><strong>来源与授权</strong><p>本词条文本来自失传媒体中文维基，以 CC BY-SA 4.0 授权。图片、音频等媒体可能另有授权。</p><a>查看原文</a></footer>`}
    </div>`;
  }

  function screenForum() {
    return `<div class="screen forum">
      <header class="sub-head"><h1>论坛</h1><p>社区讨论与词条关联讨论。</p></header>
      ${state === 'loading' ? skeleton(5) : state === 'error' ? errorBox() : `
        ${D.forum.groups.map((g) => `
        <section class="forum-group"><h2>${e(g.name)}</h2>
          ${g.categories.map((c) => `<div class="category-card">
            <div class="category-main"><h3>${e(c.title)}</h3><p>${e(c.desc)}</p>
            <div class="category-meta"><span>${c.threads} 主题</span><span>${c.posts} 帖</span>${avatar(c.avatar, c.last, 'xs')}<span>${e(c.last)}</span></div></div>
            <span class="row-arrow">→</span>
          </div>`).join('')}
        </section>`).join('')}
        <section class="forum-group"><h2>最近主题</h2>${D.forum.threads.map((t) => `<div class="thread-row" data-go="thread"><span class="thread-title">${e(t.title)}</span><span class="thread-meta">${e(t.author)} · ${t.replies} 回复 · ${e(t.time)}</span></div>`).join('')}</section>`}
    </div>`;
  }

  function screenThread() {
    return `<div class="screen thread">
      <div class="article-toolbar"><button class="icon-btn" data-go="forum">←</button><span class="toolbar-label">讨论</span><span class="toolbar-spacer"></span><button class="icon-btn">⋯</button></div>
      <header class="thread-head"><div class="breadcrumb">代码及维基使用求助</div><h1>${e(D.forum.posts[0].title)}</h1><p>发起人 ${avatar(9539967, 'Thyj_w', 'xs')} Thyj_w · 3 篇</p></header>
      ${D.forum.posts.map((p) => `<article class="post">
        <div class="post-head">${avatar(p.avatar, p.author)}<div><strong>${e(p.author)}</strong><span>${e(p.time)}</span></div></div>
        ${p.title && p.title !== D.forum.posts[0].title ? `<h2 class="post-title">${e(p.title)}</h2>` : ''}
        <p>${e(p.body)}</p>
        ${p.quote ? `<blockquote>${e(p.quote)}</blockquote>` : ''}
        ${p.note ? `<p class="small-note">${e(p.note)}</p>` : ''}
        <div class="post-actions"><button>回复</button><button>引用</button></div>
      </article>`).join('')}
      <div class="thread-footer"><button class="primary" data-official>在官方网页回复</button><p>应用内只读；回复在 Wikidot 官方页面完成。</p></div>
    </div>`;
  }

  function screenProfile() {
    const u = D.user;
    return `<div class="screen profile">
      <div class="article-toolbar"><button class="icon-btn" data-go="thread">←</button><span class="toolbar-label">用户</span><span class="toolbar-spacer"></span></div>
      <header class="profile-head">${avatar(u.id, u.name, 'lg')}
        <div><h1>${e(u.name)}</h1><div class="profile-badges">${badge('本站成员')} ${badge('自 ' + u.joined)}</div><p class="muted">Wikidot 注册于 ${u.registered}</p></div>
      </header>
      <section class="block"><h2>简介</h2><p>${e(u.intro)}</p></section>
      <section class="block"><h2>近期参与</h2><div class="contribution"><strong>${e(u.recent.title)}</strong><span>${e(u.recent.note)} · ${e(u.recent.date)}</span></div></section>
      <section class="block"><h2>资料边界</h2><p class="muted">只展示公开用户名、头像、注册与加入时间、公开简介；不展示真实姓名、联系方式或位置。</p></section>
      <div class="thread-footer"><button class="primary">查看 Wikidot 主页</button><p>资料来自 Wikidot 公开页面，可能已过时。</p></div>
    </div>`;
  }

  function screenMe() {
    return `<div class="screen me">
      <header class="sub-head"><h1>我的</h1><p>阅读、收藏与官方协作入口。</p></header>
      <section class="account-card"><div class="account-status"><span class="status-dot"></span><div><strong>官方网页会话</strong><span>官方页面显示未登录</span></div></div><button class="primary" data-official>打开官方登录</button><p class="muted">登录在 Wikidot 官方页面完成；浏览器会话不会显示为应用内原生登录。</p></section>
      <section class="block"><h2>阅读</h2><div class="menu-row"><span>收藏</span><span>12</span></div><div class="menu-row"><span>阅读历史</span><span>36</span></div><div class="menu-row"><span>已缓存</span><span>18</span></div></section>
      <section class="block"><h2>偏好</h2><div class="menu-row"><span>阅读排版</span><span>衬线 · 标准</span></div><div class="menu-row"><span>标签订阅</span><span>3 个</span></div><div class="menu-row"><span>外观</span><span>跟随系统</span></div></section>
      <section class="block"><h2>社区</h2><div class="menu-row" data-go="forum"><span>浏览论坛</span><span>→</span></div><div class="menu-row"><span>本地草稿编辑器</span><span>→</span></div><div class="menu-row"><span>站规与联系站务</span><span>→</span></div></section>
      <p class="version">LMWiki CN 0.1 · 非官方客户端</p>
    </div>`;
  }

  const screens = {
    home: screenHome,
    explore: screenExplore,
    article: screenArticle,
    forum: screenForum,
    thread: screenThread,
    profile: screenProfile,
    me: screenMe,
  };

  function renderTabs() {
    const items = [
      ['home', '首页'], ['explore', '探索'], ['forum', '论坛'], ['me', '我的'],
    ];
    tabbar.innerHTML = items.map(([key, label]) => `<button class="tab ${screen === key ? 'active' : ''}" data-tab="${key}"><span class="tab-icon">${key === 'home' ? '⌂' : key === 'explore' ? '⌕' : key === 'forum' ? '◫' : '☰'}</span><span>${label}</span></button>`).join('');
  }

  function render() {
    app.innerHTML = (screens[screen] || screens.home)();
    renderTabs();
    app.scrollTop = 0;
  }

  document.addEventListener('click', (event) => {
    const tab = event.target.closest('[data-tab]');
    if (tab) { screen = tab.dataset.tab; state = 'normal'; render(); return; }
    const go = event.target.closest('[data-go]');
    if (go) { screen = go.dataset.go; if (screen === 'article') state = 'normal'; render(); return; }
    const retry = event.target.closest('[data-retry]');
    if (retry) { state = 'normal'; render(); return; }
    const official = event.target.closest('[data-official]');
    if (official) { alert('原型：正式客户端会在此打开受控的 Wikidot 官方页面容器。'); }
  });

  const devbar = document.getElementById('devbar');
  if (devbar) {
    const labels = { home: '首页', explore: '探索', article: '词条', forum: '论坛', thread: '主题', profile: '用户', me: '我的' };
    devbar.innerHTML = `<h2>Direction ${direction.toUpperCase()}</h2>
      <p>点击切换屏幕；截图时使用 ?chrome=0&amp;screen=…&amp;theme=…</p>
      <div class="dev-screens">${Object.entries(labels).map(([key, label]) => `<button data-dev-screen="${key}" class="${screen === key ? 'active' : ''}">${label}</button>`).join('')}</div>
      <div class="dev-row"><button data-dev-theme>${theme === 'dark' ? '切到浅色' : '切到深色'}</button><button data-dev-state>${state === 'normal' ? '加载/错误态' : '恢复正常'}</button></div>`;
    devbar.addEventListener('click', (event) => {
      const sbtn = event.target.closest('[data-dev-screen]');
      if (sbtn) { screen = sbtn.dataset.devScreen; state = 'normal'; render(); devbar.querySelectorAll('[data-dev-screen]').forEach((b) => b.classList.toggle('active', b === sbtn)); return; }
      if (event.target.closest('[data-dev-theme]')) { theme = theme === 'dark' ? 'light' : 'dark'; document.body.classList.toggle('dark', theme === 'dark'); event.target.closest('button').textContent = theme === 'dark' ? '切到浅色' : '切到深色'; return; }
      if (event.target.closest('[data-dev-state]')) { state = state === 'normal' ? 'loading' : state === 'loading' ? 'error' : 'normal'; render(); event.target.closest('button').textContent = state === 'normal' ? '加载/错误态' : state === 'loading' ? '切到错误态' : '恢复正常'; }
    });
  }

  render();
})();
