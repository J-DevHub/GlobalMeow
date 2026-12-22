package api

import "net/http"

func (s *Server) handleAdminPage(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	_, _ = w.Write([]byte(adminHTML))
}

const adminHTML = `<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>歪果喵 GlobalMeow · Admin 管理后台</title>
<style>
  :root{--bg:#f5f7fb;--card:#fff;--text:#182033;--muted:#6b7280;--primary:#4f46e5;--danger:#dc2626;--ok:#16a34a;--border:#e5e7eb}
  *{box-sizing:border-box}body{margin:0;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;background:var(--bg);color:var(--text)}
  .wrap{max-width:1080px;margin:0 auto;padding:20px}
  .card{background:var(--card);border:1px solid var(--border);border-radius:16px;padding:20px;margin-bottom:16px;box-shadow:0 4px 18px rgba(15,23,42,.04)}
  h1,h2,h3{margin:0 0 12px}
  .row{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
  input,select,textarea{padding:9px 12px;border:1px solid var(--border);border-radius:10px;font-size:14px;outline:none}
  input:focus,select:focus{border-color:var(--primary)}
  button{padding:9px 14px;border:none;border-radius:10px;background:var(--primary);color:#fff;font-weight:600;cursor:pointer}
  button.sec{background:#eef2ff;color:var(--primary)}button.danger{background:var(--danger)}button.ok{background:var(--ok)}
  button:disabled{opacity:.5;cursor:not-allowed}
  table{width:100%;border-collapse:collapse;font-size:13px}th,td{padding:10px 8px;border-bottom:1px solid var(--border);text-align:left;vertical-align:middle}
  .badge{display:inline-block;padding:2px 8px;border-radius:999px;font-size:11px;font-weight:700;background:#eef2ff;color:var(--primary)}
  .badge.vip{background:#fef3c7;color:#b45309}.badge.ban{background:#fee2e2;color:#b91c1c}.badge.ok{background:#dcfce7;color:#15803d}
  .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:12px}
  .stat{background:#f8fafc;border:1px solid var(--border);border-radius:12px;padding:14px}
  .stat b{font-size:24px;display:block;margin-top:4px}
  .tabs button{background:#e5e7eb;color:#111}.tabs button.active{background:var(--primary);color:#fff}
  pre{background:#0f172a;color:#e2e8f0;padding:12px;border-radius:10px;overflow:auto;max-height:260px;font-size:12px}
  .hide{display:none}
  .muted{color:var(--muted);font-size:12px}
  img.av{width:32px;height:32px;border-radius:50%;object-fit:cover;background:#e5e7eb}
</style>
</head>
<body>
<div class="wrap">
  <div class="row" style="justify-content:space-between;margin-bottom:14px">
    <div><h1 style="margin:0">歪果喵 · Admin 后台</h1><div class="muted" id="verText">GlobalMeow Server</div></div>
    <button class="sec hide" id="logoutBtn" onclick="logout()">退出登录</button>
  </div>

  <div class="card" id="loginCard" style="max-width:420px;margin:60px auto">
    <h2>管理员登录</h2>
    <div style="display:grid;gap:10px">
      <input id="loginEmail" placeholder="管理员邮箱" value="admin@globalmeow.local">
      <input id="loginPass" type="password" placeholder="管理员密码">
      <button onclick="login()">登录后台</button>
      <div class="muted" id="loginMsg"></div>
    </div>
  </div>

  <div id="app" class="hide">
    <div class="row tabs" style="margin-bottom:14px">
      <button class="active" onclick="showTab('overview',this)">总览与升级</button>
      <button onclick="showTab('users',this)">用户与 VIP</button>
      <button onclick="showTab('vipkeys',this)">VIP 卡密</button>
      <button onclick="showTab('smtp',this)">发信与防刷</button>
      <button onclick="showTab('backup',this)">加密备份迁移</button>
      <button onclick="showTab('audit',this)">审计日志</button>
    </div>

    <div id="tab-overview">
      <div class="card grid" id="statsGrid"></div>
      <div class="card">
        <div class="row" style="justify-content:space-between;margin-bottom:10px">
          <h3 style="margin:0">一键升级服务端（Docker Compose）</h3>
          <div class="row" style="gap:6px">
            <span class="badge" id="curVerBadge">当前版本 -</span>
            <span class="badge" id="latestVerBadge">最新版本检测中</span>
            <span class="badge" id="agentBadge">Agent 检测中</span>
          </div>
        </div>
        <p class="muted" id="agentInfo" style="margin:0 0 12px">正在检测宿主机升级 Agent...</p>
        <div class="row">
          <button id="triggerUpdateBtn" type="button" onclick="triggerUpdate()">一键升级服务端</button>
          <button type="button" class="sec" onclick="loadUpdateStatus()">刷新状态</button>
        </div>
        <div id="updateMsg" style="margin-top:10px;font-size:13px;font-weight:600"></div>
        <pre id="updateLog" style="margin-top:10px">暂无升级日志</pre>
      </div>
    </div>

    <div id="tab-users" class="hide">
      <div class="card">
        <div class="row" style="margin-bottom:12px">
          <input id="userQ" placeholder="搜索邮箱 / 昵称 / ID" style="flex:1">
          <select id="userFilter"><option value="all">全部</option><option value="vip">仅 VIP</option><option value="banned">已封禁</option></select>
          <button onclick="loadUsers()">搜索</button>
        </div>
        <div style="overflow:auto">
          <table><thead><tr><th>头像</th><th>用户</th><th>状态</th><th>VIP 订阅</th><th>操作</th></tr></thead><tbody id="usersBody"></tbody></table>
        </div>
      </div>
    </div>

    <div id="tab-vipkeys" class="hide">
      <div class="card">
        <h3>生成 VIP 卡密（支持批量随机 / 自定义卡密）</h3>
        <div class="row" style="margin-bottom:10px">
          <button type="button" class="sec" onclick="setKeyDays(7)">7 天</button>
          <button type="button" class="sec" onclick="setKeyDays(30)">30 天</button>
          <button type="button" class="sec" onclick="setKeyDays(90)">90 天</button>
          <button type="button" class="sec" onclick="setKeyDays(365)">365 天</button>
          <button type="button" class="sec" onclick="setKeyDays(36500)">永久</button>
        </div>
        <div class="grid">
          <input id="vkDays" type="number" value="30" placeholder="兑换天数（36500=永久）">
          <input id="vkCount" type="number" value="5" placeholder="批量数量 (1~200)">
          <input id="vkPrefix" value="GM" placeholder="随机前缀（如 GM）">
          <input id="vkCustom" placeholder="自定义卡密（填此项则生成单个指定卡密）">
          <input id="vkNote" placeholder="备注（如：活动赠送）">
        </div>
        <div class="row" style="margin-top:12px">
          <button id="genVipBtn" type="button" onclick="generateVipKeys()">生成卡密</button>
          <button type="button" class="sec hide" id="copyBatchBtn" onclick="copyLastGenerated()">一键复制本次生成</button>
        </div>
        <div id="vkMsg" style="margin-top:8px;font-size:13px;font-weight:600"></div>
        <pre id="vkOutput" class="hide" style="margin-top:10px"></pre>
      </div>
      <div class="card">
        <div class="row" style="margin-bottom:12px">
          <input id="vkQ" placeholder="搜索卡密 / 备注 / 兑换人邮箱" style="flex:1">
          <select id="vkFilter"><option value="all">全部</option><option value="unused">未使用</option><option value="used">已使用</option></select>
          <button type="button" onclick="loadVipKeys()">查询</button>
        </div>
        <div style="overflow:auto">
          <table><thead><tr><th>卡密</th><th>天数</th><th>状态</th><th>备注 / 兑换人</th><th>操作</th></tr></thead><tbody id="vkBody"></tbody></table>
        </div>
      </div>
    </div>

    <div id="tab-smtp" class="hide">
      <div class="card">
        <h3>注册防刷设置</h3>
        <div class="row">
          <label><input type="checkbox" id="regEnabled"> 允许新用户注册</label>
          <label>单 IP 每日注册上限 <input type="number" id="regLimit" style="width:80px"></label>
        </div>
        <div style="margin-top:10px">
          <div class="muted">额外拦截的临时邮箱域名（逗号分隔）</div>
          <input id="blockedDomains" style="width:100%;margin-top:4px" placeholder="example.com,spam.net">
        </div>
      </div>
      <div class="card">
        <h3>主发信通道 SMTP（支持 QQ / 163 / 126 / Gmail / Resend）</h3>
        <div class="grid">
          <select id="pProv" onchange="applyPreset('p')"><option value="qq">QQ 邮箱 (smtp.qq.com)</option><option value="163">网易 163 (smtp.163.com)</option><option value="126">网易 126 (smtp.126.com)</option><option value="gmail">Gmail (smtp.gmail.com)</option><option value="resend">Resend SMTP</option><option value="custom">自定义</option></select>
          <input id="pHost" placeholder="SMTP 主机（预设自动填充）">
          <input id="pPort" type="number" placeholder="端口 (465/587)">
          <input id="pUser" placeholder="发信账号邮箱">
          <input id="pPass" type="password" placeholder="授权码（留空保留原值）">
          <input id="pFrom" placeholder="发件地址（可选）">
        </div>
        <h3 style="margin-top:16px">备用发信通道（主通道失败自动切换）</h3>
        <div class="grid">
          <select id="fProv" onchange="applyPreset('f')"><option value="">不启用</option><option value="qq">QQ 邮箱</option><option value="163">网易 163</option><option value="126">网易 126</option><option value="gmail">Gmail</option><option value="resend">Resend SMTP</option><option value="custom">自定义</option></select>
          <input id="fHost" placeholder="SMTP 主机">
          <input id="fPort" type="number" placeholder="端口">
          <input id="fUser" placeholder="备用发信账号">
          <input id="fPass" type="password" placeholder="备用授权码（留空保留）">
          <input id="fFrom" placeholder="备用发件地址（可选）">
        </div>
        <div class="row" style="margin-top:14px">
          <button id="saveSmtpBtn" type="button" onclick="saveSettings()">保存设置</button>
          <input id="testMailTo" placeholder="测试收件邮箱">
          <button id="testSmtpBtn" type="button" class="sec" onclick="testSMTP()">发送测试邮件</button>
        </div>
        <div id="smtpMsg" style="margin-top:10px;font-size:13px;font-weight:600"></div>
      </div>
    </div>

    <div id="tab-backup" class="hide">
      <div class="card">
        <h3>导出全量加密备份（.gmbak）</h3>
        <p class="muted">使用 <b>Argon2id + AES-256-GCM</b> 强加密打包全部用户数据库快照与头像缩略图。<b>请务必妥善保存口令，口令不会保存在备份包中，丢失无法破解恢复！</b></p>
        <div class="row">
          <input id="expPass" type="password" placeholder="设置备份加密口令（至少 8 位）" style="min-width:260px">
          <button class="ok" onclick="exportBackup()">一键导出加密备份</button>
        </div>
      </div>
      <div class="card">
        <h3>从加密备份恢复 / 迁移</h3>
        <div class="row">
          <input id="impFile" type="file" accept=".gmbak">
          <input id="impPass" type="password" placeholder="输入导出时的备份口令">
          <button class="danger" onclick="restoreBackup()">解密并恢复</button>
        </div>
        <div class="muted" id="backupMsg" style="margin-top:8px"></div>
      </div>
    </div>

    <div id="tab-audit" class="hide">
      <div class="card"><table><thead><tr><th>时间</th><th>操作</th><th>目标用户</th><th>IP</th><th>详情</th></tr></thead><tbody id="auditBody"></tbody></table></div>
    </div>
  </div>
</div>
<script>
let token = localStorage.getItem('gm_admin_token') || '';
const H = () => ({ 'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json' });
async function api(url, opts={}) {
  const r = await fetch(url, opts);
  const d = await r.json().catch(()=>({}));
  if (!r.ok) throw new Error(d.error || ('HTTP ' + r.status));
  return d;
}
function showTab(name, btn){
  document.querySelectorAll('[id^="tab-"]').forEach(el=>el.classList.add('hide'));
  document.getElementById('tab-'+name).classList.remove('hide');
  document.querySelectorAll('.tabs button').forEach(b=>b.classList.remove('active'));
  if(btn) btn.classList.add('active');
  if(name==='overview'){loadOverview();loadUpdateStatus();}
  if(name==='users') loadUsers();
  if(name==='vipkeys') loadVipKeys();
  if(name==='smtp') loadSettings();
  if(name==='audit') loadAudit();
}
async function login(){
  try{
    const d = await api('/api/v1/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:loginEmail.value,password:loginPass.value,deviceName:'web-admin'})});
    if(d.user.role!=='admin') throw new Error('该账号不是管理员');
    token = d.accessToken; localStorage.setItem('gm_admin_token', token);
    enter();
  }catch(e){loginMsg.textContent=e.message;}
}
function logout(){localStorage.removeItem('gm_admin_token');token='';location.reload();}
function enter(){
  loginCard.classList.add('hide');app.classList.remove('hide');logoutBtn.classList.remove('hide');
  loadOverview();loadUpdateStatus();
}
async function loadOverview(){
  try{
    const d = await api('/api/v1/admin/overview',{headers:H()});
    verText.textContent = 'GlobalMeow Server ' + d.version;
    statsGrid.innerHTML =
      '<div class="stat"><span class="muted">总用户</span><b>'+d.totalUsers+'</b></div>'+
      '<div class="stat"><span class="muted">有效 VIP</span><b>'+d.vipUsers+'</b></div>'+
      '<div class="stat"><span class="muted">已封禁</span><b>'+d.bannedUsers+'</b></div>'+
      '<div class="stat"><span class="muted">同步记录数</span><b>'+d.syncRecords+'</b></div>';
  }catch(e){if(e.message.includes('登录')||e.message.includes('401'))logout();}
}
let updatePollTimer = null;
function setUpdateMsg(text, color){
  const el = document.getElementById('updateMsg');
  if (!el) return;
  el.textContent = text;
  el.style.color = color || '#6b7280';
}
function stopUpdatePolling(){
  if (updatePollTimer) {
    clearTimeout(updatePollTimer);
    updatePollTimer = null;
  }
}
function scheduleUpdatePoll(){
  stopUpdatePolling();
  updatePollTimer = setTimeout(() => loadUpdateStatus(true), 2500);
}
async function loadUpdateStatus(fromPoll=false){
  try{
    const d = await api('/api/v1/admin/system/update/status',{headers:H()});
    const st = d.status || { state: d.state || 'idle', message: d.message || '' };
    const curVer = d.currentVersion || d.version || '-';
    const latestVer = d.latestVersion || '';
    const curBadge = document.getElementById('curVerBadge');
    const latestBadge = document.getElementById('latestVerBadge');
    const agentBadge = document.getElementById('agentBadge');
    curBadge.textContent = '当前 ' + curVer;
    if (latestVer) {
      latestBadge.textContent = d.hasUpdate ? ('发现新版本 ' + latestVer) : ('最新 ' + latestVer);
      latestBadge.className = d.hasUpdate ? 'badge vip' : 'badge ok';
    } else {
      latestBadge.textContent = 'GitHub 版本未知';
      latestBadge.className = 'badge';
    }
    agentBadge.textContent = d.agentOnline ? 'Agent 在线' : 'Agent 离线';
    agentBadge.className = d.agentOnline ? 'badge ok' : 'badge ban';
    document.getElementById('verText').textContent = 'GlobalMeow Server ' + curVer;
    document.getElementById('agentInfo').textContent =
      (d.agentOnline ? '✅ 宿主机升级 Agent 在线' : '⚠️ 升级 Agent 离线（请在宿主机执行 sudo bash deploy/install-updater.sh）') +
      ' · 状态：' + st.state;
    const logEl = document.getElementById('updateLog');
    logEl.textContent = d.log || '暂无升级日志';
    logEl.scrollTop = logEl.scrollHeight;
    if (st.state === 'queued' || st.state === 'running') {
      setUpdateMsg('⏳ ' + (st.message || '正在执行升级，自动刷新日志中...'), '#4f46e5');
      scheduleUpdatePoll();
    } else if (st.state === 'success') {
      setUpdateMsg('✅ ' + (st.message || '升级成功！'), '#16a34a');
      stopUpdatePolling();
    } else if (st.state === 'error') {
      setUpdateMsg('❌ ' + (st.message || '升级失败，请查看下方日志'), '#dc2626');
      stopUpdatePolling();
    } else if (!fromPoll) {
      setUpdateMsg('', '#6b7280');
    }
  }catch(e){
    if (fromPoll) {
      setUpdateMsg('⏳ 容器正在重启中，稍后自动重连...', '#4f46e5');
      scheduleUpdatePoll();
    } else {
      setUpdateMsg('❌ 获取状态失败：' + e.message, '#dc2626');
    }
  }
}
async function triggerUpdate(){
  if(!confirm('确认拉取最新代码并重建重启 Docker 容器？')) return;
  const btn = document.getElementById('triggerUpdateBtn');
  btn.disabled = true;
  btn.textContent = '触发中...';
  setUpdateMsg('⏳ 正在向宿主机 Agent 发送升级指令...', '#4f46e5');
  try{
    const d = await api('/api/v1/admin/system/update/trigger',{method:'POST',headers:H()});
    setUpdateMsg('⏳ ' + (d.status?.message || '已排队，正在等待构建日志...'), '#4f46e5');
    scheduleUpdatePoll();
  }catch(e){
    setUpdateMsg('❌ 触发失败：' + e.message, '#dc2626');
  }finally{
    btn.disabled = false;
    btn.textContent = '一键升级服务端';
  }
}
async function loadUsers(){
  const body = document.getElementById('usersBody');
  try{
    const d = await api('/api/v1/admin/users?q='+encodeURIComponent(document.getElementById('userQ').value)+'&filter='+document.getElementById('userFilter').value,{headers:H()});
    if (!d.users || d.users.length === 0) {
      body.innerHTML = '<tr><td colspan="5" class="muted" style="text-align:center;padding:24px">暂无注册用户</td></tr>';
      return;
    }
    body.innerHTML = d.users.map(u=>{
      const vip = u.subscription?.isVip ? '<span class="badge vip">'+u.subscription.planCode+'</span>' : '<span class="muted">免费</span>';
      const st = u.status==='active' ? '<span class="badge ok">正常</span>' : '<span class="badge ban">已封禁</span>';
      const av = u.avatarUrl ? '<img class="av" src="'+u.avatarUrl+'">' : '<span class="muted">-</span>';
      return '<tr><td>'+av+'</td><td><b>'+u.nickname+'</b><div class="muted">'+u.email+'</div></td><td>'+st+'</td><td>'+vip+'</td><td class="row">'+
        '<button class="sec" onclick="grantVip(\''+u.id+'\')">+VIP</button>'+
        '<button class="sec" onclick="delVip(\''+u.id+'\')">删VIP</button>'+
        '<button class="sec" onclick="toggleBan(\''+u.id+'\','+(u.status==='active')+')">'+(u.status==='active'?'封禁':'解封')+'</button>'+
        '<button class="danger" onclick="delUser(\''+u.id+'\')">删除</button></td></tr>';
    }).join('');
  }catch(e){
    body.innerHTML = '<tr><td colspan="5" style="color:#dc2626;text-align:center;padding:24px">加载失败：'+e.message+'</td></tr>';
  }
}
async function grantVip(id){
  const plan = prompt('输入套餐：vip_monthly / vip_yearly / lifetime','vip_monthly'); if(!plan) return;
  const days = parseInt(prompt('自定义天数（0=默认）','0')||'0',10);
  await api('/api/v1/admin/users/'+id+'/subscription',{method:'POST',headers:H(),body:JSON.stringify({planCode:plan,days})});
  loadUsers();
}
async function delVip(id){if(!confirm('确认删除该用户订阅？'))return;await api('/api/v1/admin/users/'+id+'/subscription',{method:'DELETE',headers:H()});loadUsers();}
async function toggleBan(id,ban){
  const reason = ban ? (prompt('封禁原因','违规操作')||'') : '';
  await api('/api/v1/admin/users/'+id+'/ban',{method:'POST',headers:H(),body:JSON.stringify({banned:ban,reason})});
  loadUsers();
}
async function delUser(id){if(!confirm('确认永久删除该用户及其头像与全部同步数据？'))return;await api('/api/v1/admin/users/'+id,{method:'DELETE',headers:H()});loadUsers();}
let lastGeneratedKeys = [];
function setKeyDays(d){ document.getElementById('vkDays').value = d; }
function copyText(t){
  if (navigator.clipboard && navigator.clipboard.writeText) {
    navigator.clipboard.writeText(t).then(()=>alert('已复制到剪贴板')).catch(()=>prompt('请手动复制：', t));
  } else {
    prompt('请手动复制：', t);
  }
}
function copyLastGenerated(){
  if(!lastGeneratedKeys.length) return;
  copyText(lastGeneratedKeys.join('\n'));
}
async function generateVipKeys(){
  const btn = document.getElementById('genVipBtn');
  const msg = document.getElementById('vkMsg');
  const out = document.getElementById('vkOutput');
  const copyBtn = document.getElementById('copyBatchBtn');
  const days = parseInt(document.getElementById('vkDays').value || '30', 10);
  const count = parseInt(document.getElementById('vkCount').value || '1', 10);
  const customCode = document.getElementById('vkCustom').value.trim();
  const prefix = document.getElementById('vkPrefix').value.trim();
  const batchNote = document.getElementById('vkNote').value.trim();
  btn.disabled = true;
  msg.style.color = '#4f46e5';
  msg.textContent = '⏳ 正在生成卡密...';
  try{
    const d = await api('/api/v1/admin/vip/tokens/generate',{
      method:'POST',
      headers:H(),
      body:JSON.stringify({count, durationDays:days, customCode, prefix, batchNote})
    });
    lastGeneratedKeys = d.codes || [];
    msg.style.color = '#16a34a';
    msg.textContent = '✅ 成功生成 ' + lastGeneratedKeys.length + ' 个卡密（' + (days >= 36500 ? '永久' : (days + ' 天')) + '）';
    out.textContent = lastGeneratedKeys.join('\n');
    out.classList.remove('hide');
    copyBtn.classList.remove('hide');
    document.getElementById('vkCustom').value = '';
    loadVipKeys();
  }catch(e){
    msg.style.color = '#dc2626';
    msg.textContent = '❌ 生成失败：' + e.message;
  }finally{
    btn.disabled = false;
  }
}
async function loadVipKeys(){
  const body = document.getElementById('vkBody');
  try{
    const q = encodeURIComponent(document.getElementById('vkQ').value.trim());
    const st = document.getElementById('vkFilter').value;
    const d = await api('/api/v1/admin/vip/tokens?q='+q+'&status='+st,{headers:H()});
    if(!d.tokens || !d.tokens.length){
      body.innerHTML = '<tr><td colspan="5" class="muted" style="text-align:center;padding:24px">暂无卡密</td></tr>';
      return;
    }
    body.innerHTML = d.tokens.map(t=>{
      const daysText = t.durationDays >= 36500 ? '永久' : (t.durationDays + ' 天');
      const badge = t.status==='unused' ? '<span class="badge ok">未使用</span>' : '<span class="badge">已使用</span>';
      const info = (t.batchNote ? t.batchNote : '-') + (t.usedByEmail ? (' · ' + t.usedByEmail) : '');
      return '<tr><td><code>'+t.code+'</code></td><td><b>'+daysText+'</b></td><td>'+badge+'</td><td class="muted">'+info+'</td><td class="row">'+
        '<button type="button" class="sec" onclick="copyText(\''+t.code+'\')">复制</button>'+
        '<button type="button" class="danger" onclick="deleteVipKey(\''+t.code+'\')">删除</button></td></tr>';
    }).join('');
  }catch(e){
    body.innerHTML = '<tr><td colspan="5" style="color:#dc2626;text-align:center;padding:24px">加载失败：'+e.message+'</td></tr>';
  }
}
async function deleteVipKey(code){
  if(!confirm('确认删除卡密 ' + code + '？')) return;
  await api('/api/v1/admin/vip/tokens/'+encodeURIComponent(code),{method:'DELETE',headers:H()});
  loadVipKeys();
}
const $ = (id) => document.getElementById(id);
const SMTP_PRESETS = {
  qq: { host: 'smtp.qq.com', port: 465 },
  '163': { host: 'smtp.163.com', port: 465 },
  '126': { host: 'smtp.126.com', port: 465 },
  gmail: { host: 'smtp.gmail.com', port: 587 },
  resend: { host: 'smtp.resend.com', port: 465 },
};
function applyPreset(prefix){
  const prov = $(prefix+'Prov').value;
  const p = SMTP_PRESETS[prov];
  if (p) {
    $(prefix+'Host').value = p.host;
    $(prefix+'Port').value = p.port;
  } else if (!prov) {
    $(prefix+'Host').value = '';
  }
}
function setSmtpMsg(text, color){
  const el = $('smtpMsg');
  if (!el) return;
  el.textContent = text;
  el.style.color = color || '#6b7280';
}
async function loadSettings(){
  try{
    const d = await api('/api/v1/admin/settings',{headers:H()});
    $('regEnabled').checked=d.regEnabled; $('regLimit').value=d.regIpDailyLimit; $('blockedDomains').value=d.blockedEmailDomains;
    $('pProv').value=d.smtpPrimary.provider||'qq'; $('pHost').value=d.smtpPrimary.host||''; $('pPort').value=d.smtpPrimary.port||465; $('pUser').value=d.smtpPrimary.user||''; $('pFrom').value=d.smtpPrimary.from||'';
    $('fProv').value=d.smtpFallback.provider||''; $('fHost').value=d.smtpFallback.host||''; $('fPort').value=d.smtpFallback.port||465; $('fUser').value=d.smtpFallback.user||''; $('fFrom').value=d.smtpFallback.from||'';
    setSmtpMsg('', '#6b7280');
  }catch(e){
    setSmtpMsg('❌ 加载设置失败：'+e.message, '#dc2626');
    if(String(e.message).includes('登录')||String(e.message).includes('401')) logout();
  }
}
async function saveSettings(){
  const btn = $('saveSmtpBtn');
  btn.disabled = true;
  btn.textContent = '保存中...';
  setSmtpMsg('⏳ 正在保存发信与防刷设置...', '#4f46e5');
  try{
    const pProvVal = $('pProv').value;
    const pHostVal = $('pHost').value.trim();
    const fProvVal = $('fProv').value;
    const fHostVal = $('fHost').value.trim();
    await api('/api/v1/admin/settings',{method:'PUT',headers:H(),body:JSON.stringify({
      regEnabled:$('regEnabled').checked,
      regIpDailyLimit:parseInt($('regLimit').value||'3',10),
      blockedEmailDomains:$('blockedDomains').value,
      smtpPrimary:{provider:pProvVal,host:pHostVal,port:parseInt($('pPort').value||'465',10),user:$('pUser').value.trim(),pass:$('pPass').value,from:$('pFrom').value.trim()},
      smtpFallback:{provider:fProvVal,host:fHostVal,port:parseInt($('fPort').value||'465',10),user:$('fUser').value.trim(),pass:$('fPass').value,from:$('fFrom').value.trim()}
    })});
    $('pPass').value = '';
    $('fPass').value = '';
    setSmtpMsg('✅ 设置已保存', '#16a34a');
  }catch(e){
    setSmtpMsg('❌ 保存失败：'+e.message, '#dc2626');
    if(String(e.message).includes('登录')||String(e.message).includes('401')) logout();
  }finally{
    btn.disabled = false;
    btn.textContent = '保存设置';
  }
}
async function testSMTP(){
  const to = $('testMailTo').value.trim();
  if(!to || !to.includes('@')){
    setSmtpMsg('❌ 请先填写正确的测试收件邮箱', '#dc2626');
    return;
  }
  const btn = $('testSmtpBtn');
  btn.disabled = true;
  btn.textContent = '发送中...';
  setSmtpMsg('⏳ 正在连接 SMTP 服务器发送测试邮件（最多等待约 20 秒）...', '#4f46e5');
  try{
    const d = await api('/api/v1/admin/smtp/test',{method:'POST',headers:H(),body:JSON.stringify({to})});
    setSmtpMsg('✅ 发送成功！使用通道：'+(d.provider||'unknown'), '#16a34a');
  }catch(e){
    setSmtpMsg('❌ 发送失败：'+e.message, '#dc2626');
  }finally{
    btn.disabled = false;
    btn.textContent = '发送测试邮件';
  }
}
async function exportBackup(){
  const r = await fetch('/api/v1/admin/backup/export',{method:'POST',headers:H(),body:JSON.stringify({passphrase:expPass.value})});
  if(!r.ok){const d=await r.json().catch(()=>({}));alert(d.error||'导出失败');return;}
  const blob = await r.blob();
  const a = document.createElement('a'); a.href=URL.createObjectURL(blob); a.download='globalmeow-backup.gmbak'; a.click();
}
async function restoreBackup(){
  if(!impFile.files[0]){alert('请选择 .gmbak 备份文件');return;}
  if(!confirm('确认用该备份覆盖当前数据库？'))return;
  const fd = new FormData(); fd.append('backup',impFile.files[0]); fd.append('passphrase',impPass.value);
  const r = await fetch('/api/v1/admin/backup/restore',{method:'POST',headers:{'Authorization':'Bearer '+token},body:fd});
  const d = await r.json().catch(()=>({}));
  backupMsg.textContent = d.message || d.error || '';
}
async function loadAudit(){
  const d = await api('/api/v1/admin/audit',{headers:H()});
  auditBody.innerHTML = d.logs.map(l=>'<tr><td>'+new Date(l.createdAt).toLocaleString()+'</td><td><span class="badge">'+l.action+'</span></td><td>'+l.targetUserId+'</td><td>'+l.ip+'</td><td class="muted">'+l.detail+'</td></tr>').join('');
}
if(token) enter();
</script>
</body></html>`
