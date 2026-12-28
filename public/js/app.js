"use strict";
// Neko-Projects client: renders the views into the Diet shell (views/index.dt). Texts: js/i18n.js
const $=id=>document.getElementById(id);
const esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const PRIO={low:"bg-secondary",medium:"bg-yellow",high:"bg-red"}, TYPE={story:"🟢",feature:"✨",improvement:"⬆️",task:"🔵",subtask:"🔹",bug:"🔴",incident:"🚨",spike:"🔬",documentation:"📘"};
const TYPES=Object.keys(TYPE);
const SCOL={todo:"bg-secondary",inprogress:"bg-blue",done:"bg-green"};
const COLORS=["blue","azure","green","teal","yellow","orange","red","pink","purple"];
let me=null,links=[],epics=[],people=[],projects=[],boards=[],bid=0,pid=0,sprints=[],issues=[],users=[],roles=[],perms=[],files=[],
    view=localStorage.getItem("view")||"board",dragId=null,cur=null,adminTab="projects",poll=null;
const modal=()=>bootstrap.Modal.getOrCreateInstance($("dlg"));
const can=p=>!!me&&me.permissions.includes(p);
const slabel=s=>t("status."+s), stlabel=s=>t("state."+s), tlabel=x=>t("type."+x);
// Users: "Full Name (login)" in selections, full name (or login) elsewhere
const person=n=>people.find(p=>p.name===n);
const pname=n=>{const p=person(n);return p&&p.fullName?p.fullName:(n||"")};
const plabel=n=>{const p=person(n);return p&&p.fullName?`${p.fullName} (${n})`:(n||"")};
async function loadPeople(){try{people=await api("GET","/api/users/directory")}catch(e){}}

// ---- API
async function api(m,u,b){
  const r=await fetch(u,{method:m,headers:{"Content-Type":"application/json","X-Lang":LANG},body:b?JSON.stringify(b):undefined});
  if(r.status===401&&u!=="/api/login"){show(true);throw new Error(t("err.notLoggedIn"))}
  if(r.status===204)return null;
  const d=await r.json().catch(()=>({}));
  if(!r.ok)throw new Error(d.error||r.status);
  return d;
}
async function apiRaw(u,opts){
  const r=await fetch(u,Object.assign({headers:{"X-Lang":LANG}},opts||{}));
  if(r.status===401){show(true);throw new Error(t("err.notLoggedIn"))}
  if(!r.ok){let m=await r.text();try{m=JSON.parse(m).error||m}catch(e){}throw new Error(m)}
  return r;
}
const apiText=async u=>(await apiRaw(u)).text();
function flash(e){const f=$("flash");f.className="alert alert-danger";f.textContent=e.message||e;f.style.display="";setTimeout(()=>f.style.display="none",4000)}
function note(m){const f=$("flash");f.className="alert alert-success";f.textContent=m;f.style.display="";setTimeout(()=>f.style.display="none",3000)}
function show(login){$("login").style.display=login?"flex":"none";$("app").style.display=login?"none":"flex"}

// ---- Language
function setLang(l){
  LANG=I18N[l]?l:"en";localStorage.setItem("lang",LANG);
  document.cookie="lang="+LANG+";path=/;max-age=31536000;samesite=lax";
  applyI18n();staticOptions();
  if(me){render();loadNotes();renderOverview()}
}
document.querySelectorAll(".js-lang").forEach(s=>s.onchange=()=>setLang(s.value));
function staticOptions(){
  const fo=(id,all,list)=>{const v=$(id).value;$(id).innerHTML=`<option value="">${t(all)}</option>`+list.map(([k,l])=>`<option value="${k}">${esc(l)}</option>`).join("");$(id).value=v};
  fo("fl_type","filter.typeAll",TYPES.map(x=>[x,tlabel(x)]));
  const ft=$("f_type").value;$("f_type").innerHTML=TYPES.map(x=>`<option value="${x}">${TYPE[x]} ${esc(tlabel(x))}</option>`).join("");$("f_type").value=ft||"task";
  fo("fl_prio","filter.prioAll",["low","medium","high"].map(x=>[x,x]));
  fo("fl_status","filter.statusAll",["todo","inprogress","done"].map(x=>[x,slabel(x)]));
  const lt=$("l_type").value;
  $("l_type").innerHTML=["blocks","blocked_by","relates","duplicates","duplicated_by"].map(k=>`<option value="${k}">${t("link."+k)}</option>`).join("");
  if(lt)$("l_type").value=lt;
  $("helpBody").innerHTML=t("help.html");
}

// ---- Permissions: elements with data-perm / data-perm-any are hidden without the right
function applyPerms(){
  document.querySelectorAll("[data-perm]").forEach(el=>el.classList.toggle("perm-hidden",!can(el.dataset.perm)));
  document.querySelectorAll("[data-perm-any]").forEach(el=>el.classList.toggle("perm-hidden",!el.dataset.permAny.split(" ").some(can)));
}
function viewAllowed(v){
  const el=document.querySelector(`#nav [data-view="${v}"]`);
  return el&&!el.classList.contains("perm-hidden");
}

// ---- Sidebars (collapsible, state in localStorage)
const html=document.documentElement;
const mobile=()=>innerWidth<992;
function toggleLeft(force){const c=html.classList.toggle("sl-collapsed",force);localStorage.setItem("sl",c?"1":"0")}
function toggleRight(force){const c=html.classList.toggle("sr-collapsed",force);localStorage.setItem("sr",c?"1":"0");if(!c)renderOverview()}
$("slToggle").onclick=()=>toggleLeft();
$("slMobile").onclick=()=>toggleLeft(false);
$("srToggle").onclick=()=>toggleRight();
$("srClose").onclick=()=>toggleRight(true);
$("sbBackdrop").onclick=()=>{if(mobile()){toggleLeft(true);toggleRight(true)}};
if(mobile())html.classList.add("sl-collapsed");
let srTab="notes";
$("srTabs").onclick=e=>{const a=e.target.closest("[data-tab]");if(!a)return;e.preventDefault();srTab=a.dataset.tab;
  document.querySelectorAll("#srTabs .nav-link").forEach(x=>x.classList.toggle("active",x===a));
  $("srNotes").style.display=srTab==="notes"?"":"none";$("srOverview").style.display=srTab==="overview"?"":"none";renderOverview()};
document.addEventListener("keydown",e=>{
  if(/INPUT|TEXTAREA|SELECT/.test(document.activeElement.tagName))return;
  if(e.key==="["){e.preventDefault();toggleLeft()}
  if(e.key==="]"){e.preventDefault();toggleRight()}
});

// ---- Start
// Only fixed, read-only navigation targets. Never use a query value as a view name.
function entryView(search){
  const starts=new URLSearchParams(search).getAll("start");
  if(starts.length!==1)return null;
  switch(starts[0]){
    case "projects": return "dashboard";
    case "kanban": return "board";
    case "todos": return "backlog";
    case "gantt": return "gantt";
    default: return null;
  }
}
let pendingView=entryView(location.search);
async function boot(){
  try{me=await api("GET","/api/me")}catch(e){return show(true)}
  show(false);$("who").textContent=me.name;
  applyPerms();
  if(pendingView){
    view=pendingView;
    pendingView=null;
    const url=new URL(location.href);
    url.searchParams.delete("start");
    history.replaceState(history.state,"",url.pathname+url.search+url.hash);
  }
  if(!viewAllowed(view))view="board";
  [projects,boards]=await Promise.all([api("GET","/api/projects"),api("GET","/api/boards")]);
  const saved=+localStorage.getItem("pid");
  if(!pid&&projects.some(p=>p.id===saved))pid=saved;
  if(!projects.some(p=>p.id===pid))pid=projects.length?projects[0].id:0;
  fillSelects();
  await loadPeople();
  await reload();
  loadNotes();clearInterval(poll);poll=setInterval(loadNotes,30000);
}
function fillSelects(){
  $("proj").innerHTML=projects.map(p=>`<option value="${p.id}" ${p.id===pid?"selected":""}>${esc(p.key)} – ${esc(p.name)}</option>`).join("");
  const bs=boards.filter(b=>b.projectId===pid);
  if(!bs.some(b=>b.id===bid))bid=bs.length?bs[0].id:0;
  $("brd").innerHTML=bs.map(b=>`<option value="${b.id}" ${b.id===bid?"selected":""}>${esc(b.name)} (${b.type})</option>`).join("");
  const p=projects.find(x=>x.id===pid);$("sbInfo").textContent=p?`${p.key} · ${me.name} (${me.role})`:me.name;
}
async function reload(){
  try{
    if(pid){[sprints,issues,epics,links]=await Promise.all([api("GET",`/api/projects/${pid}/sprints`),api("GET",`/api/projects/${pid}/issues`),api("GET",`/api/projects/${pid}/epics`),api("GET",`/api/projects/${pid}/links`)])}
    else{sprints=[];issues=[];epics=[];links=[]}
    if(view==="admin"){
      if(can("user.manage")){users=await api("GET","/api/users");await loadPeople()}
      if(can("user.manage")||can("role.manage"))roles=await api("GET","/api/roles");
      if(can("role.manage"))perms=await api("GET","/api/permissions");
    }
    if(view==="dashboard"&&pid){dash=await api("GET",`/api/projects/${pid}/dashboard`);await loadBurn()}
    if(view==="files"&&pid&&can("file.view"))await loadFiles();
    fillAssignees();render();renderOverview();
  }catch(e){flash(e)}
}

// ---- Filter (board/backlog)
const flt={q:"",type:"",prio:"",status:"",ass:"",epic:""};
const match=i=>(!flt.type||i.type===flt.type)&&(!flt.prio||i.priority===flt.prio)&&(!flt.status||i.status===flt.status)
  &&(!flt.ass||(flt.ass==="-"?!i.assignee:i.assignee===flt.ass))&&(!flt.epic||String(i.epicId)===flt.epic)
  &&(!flt.q||(i.key+" "+i.title+" "+(i.description||"")).toLowerCase().includes(flt.q));
function fillAssignees(){
  const names=[...new Set(issues.map(i=>i.assignee).filter(Boolean))].sort();
  $("fl_ass").innerHTML=`<option value="">${t("filter.assAll")}</option><option value="-">${t("common.unassigned")}</option>`
    +(me&&!names.includes(me.name)?"":`<option value="${esc(me.name)}">${t("filter.mine")}</option>`)+names.map(n=>`<option value="${esc(n)}">${esc(plabel(n))}</option>`).join("");
  if(![...$("fl_ass").options].some(o=>o.value===flt.ass))flt.ass="";
  $("fl_ass").value=flt.ass;
  $("fl_epic").innerHTML=`<option value="">${t("filter.epicAll")}</option><option value="0">${t("filter.noEpic")}</option>`+epics.map(e=>`<option value="${e.id}">${esc(e.name)}</option>`).join("");
  if(![...$("fl_epic").options].some(o=>o.value===flt.epic))flt.epic="";
  $("fl_epic").value=flt.epic;
}
const isBlocked=i=>links.some(l=>l.type==="blocks"&&l.toId===i.id&&((issues.find(x=>x.id===l.fromId)||{}).status!=="done"));
const epicOf=id=>epics.find(e=>e.id===id);
const epicBadge=i=>{const e=i.epicId&&epicOf(i.epicId);return e?`<span class="badge bg-${e.color}-lt" title="${esc(e.key)}">${esc(e.name)}</span>`:""};
const cardHtml=i=>`<div class="card mb-2" ${can("issue.edit")?'draggable="true"':""} data-issue="${i.id}"><div class="card-body p-2">
  <div>${esc(i.title)}</div>${(epicBadge(i)||isBlocked(i))?`<div class="mt-1">${isBlocked(i)?`<span class="badge bg-red-lt">⛔ ${t("issue.blocked")}</span> `:""}${epicBadge(i)}</div>`:""}<div class="d-flex justify-content-between mt-2 text-secondary small">
  <span><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> ${esc(i.key)}</span>
  <span>${i.points?`<span class="badge bg-blue-lt">${i.points}</span> `:""}<span class="badge ${PRIO[i.priority]} text-white">${i.priority}</span> <span title="${t("issue.responsible")}">👤 ${esc(pname(i.assignee))||`<span class="text-danger">${t("common.unassigned")}</span>`}</span></span></div>${i.dueDate?`<div class="small mt-1 ${i.status!=="done"&&i.dueDate<todayIso()?"text-danger":"text-secondary"}">📅 ${esc(i.dueDate)}</div>`:""}</div></div>`;
const noProject=()=>`<div class="alert alert-info">${t("common.noProject")}</div>`;

function boardHtml(){
  if(!pid)return noProject();
  const b=boards.find(x=>x.id===bid);
  if(!b)return `<div class="alert alert-info">${t("board.none")}</div>`;
  let items,head;
  if(b.type==="scrum"){
    const sp=sprints.find(x=>x.state==="active");
    if(!sp)return `<h2>${esc(b.name)}</h2><div class="alert alert-info">${t("board.noSprint")}</div>`;
    items=issues.filter(i=>i.sprintId===sp.id&&match(i));
    head=`<h2 class="m-0">${esc(b.name)} · ${esc(sp.name)}</h2>${can("sprint.manage")?`<button class="btn btn-outline-secondary ms-auto" data-act="complete" data-id="${sp.id}">${t("sprint.complete")}</button>`:""}`;
  }else{
    const closed=new Set(sprints.filter(x=>x.state==="closed").map(x=>x.id));
    items=issues.filter(i=>!closed.has(i.sprintId)&&match(i));
    head=`<h2 class="m-0">${esc(b.name)} · Kanban</h2>`;
  }
  return `<div class="d-flex align-items-center mb-3">${head}</div><div class="row">`+["todo","inprogress","done"].map(st=>{
    const l=items.filter(i=>i.status===st);
    return `<div class="col-md-4"><h3>${slabel(st)} <span class="badge">${l.length}</span></h3><div class="kcol" data-status="${st}">${l.map(cardHtml).join("")}</div></div>`}).join("")+`</div>`;
}
function backlogHtml(){
  if(!pid)return noProject();
  const row=i=>`<div class="list-group-item" data-issue="${i.id}"><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> <b>${esc(i.key)}</b> ${esc(i.title)} ${isBlocked(i)?"⛔ ":""}${epicBadge(i)}
    <span class="float-end">${i.dueDate?`<span class="text-secondary small me-2">📅 ${esc(i.dueDate)}</span>`:""}<span class="badge ${PRIO[i.priority]} text-white">${i.priority}</span> 👤 ${esc(pname(i.assignee))}</span></div>`;
  const box=(title,badge,btn,items)=>`<div class="card mb-3"><div class="card-header"><h3 class="card-title">${title} ${badge}</h3>
    <div class="ms-auto">${btn}</div></div><div class="list-group list-group-flush">${items.filter(match).map(row).join("")||`<div class="list-group-item text-secondary">${t("common.empty")}</div>`}</div></div>`;
  const live=sprints.filter(s=>s.state!=="closed").map(s=>box(esc(s.name),`<span class="badge ${s.state==="active"?"bg-green":"bg-secondary"} text-white">${stlabel(s.state)}</span>`,
    s.state==="planned"&&can("sprint.manage")?`<button class="btn btn-sm" data-act="start" data-id="${s.id}">${t("sprint.start")}</button>`:"",issues.filter(i=>i.sprintId===s.id))).join("");
  return (can("sprint.manage")?`<div class="input-group mb-3 w-50"><input id="spname" class="form-control" placeholder="${t("sprint.newPh")}"><button class="btn" data-act="newsprint">+ Sprint</button></div>`:"")
    +live+box("Backlog","","",issues.filter(i=>!i.sprintId||!sprints.some(s=>s.id===i.sprintId&&s.state!=="closed")));
}

// ---- Administration: projects & boards, users, roles & rights
function adminHtml(){
  const tabs=[["projects","admin.projects","project.manage"],["users","admin.users","user.manage"],["roles","admin.roles","role.manage"]].filter(x=>can(x[2]));
  if(!tabs.length)return "";
  if(!tabs.some(x=>x[0]===adminTab))adminTab=tabs[0][0];
  const nav=`<ul class="nav nav-tabs mb-3">${tabs.map(([k,l])=>`<li class="nav-item"><a href="#" class="nav-link ${k===adminTab?"active":""}" data-act="admintab" data-id="${k}">${t(l)}</a></li>`).join("")}</ul>`;
  return nav+(adminTab==="projects"?adminProjectsHtml():adminTab==="users"?adminUsersHtml():adminRolesHtml());
}
function adminProjectsHtml(){
  const typeSel=(id,v)=>`<select id="${id}" class="form-select form-select-sm w-auto"><option ${v==="scrum"?"selected":""}>scrum</option><option ${v==="kanban"?"selected":""}>kanban</option></select>`;
  const projBlock=p=>`<div class="border rounded p-2 mb-3">
    <div class="d-flex gap-2 align-items-center mb-2"><span class="badge bg-blue-lt">${esc(p.key)}</span>
     <input id="pn_${p.id}" class="form-control form-control-sm w-auto" value="${esc(p.name)}">
     <button class="btn btn-sm" data-act="renproject" data-id="${p.id}">${t("admin.rename")}</button>
     <button class="btn btn-sm btn-outline-danger ms-auto" data-act="delproject" data-id="${p.id}" data-confirm="1">${t("admin.deleteProject")}</button></div>
    <table class="table table-sm mb-2">${boards.filter(b=>b.projectId===p.id).map(b=>`<tr>
     <td><input id="bn_${b.id}" class="form-control form-control-sm" value="${esc(b.name)}"></td><td>${typeSel("bt_"+b.id,b.type)}</td>
     <td class="text-end"><button class="btn btn-sm" data-act="saveboard" data-id="${b.id}">${t("common.save")}</button>
      <button class="btn btn-sm btn-outline-danger" data-act="delboard" data-id="${b.id}" data-confirm="1">×</button></td></tr>`).join("")}</table>
    <div class="d-flex gap-2"><input id="nb_${p.id}" class="form-control form-control-sm" placeholder="${t("admin.newBoard")}">${typeSel("nbt_"+p.id,"scrum")}
     <button class="btn btn-sm btn-primary" data-act="addboard" data-id="${p.id}">+ Board</button></div></div>`;
  return `<div class="card mb-3"><div class="card-header"><h3 class="card-title">${t("admin.projects")}</h3></div><div class="card-body">
   ${projects.map(projBlock).join("")||`<div class="text-secondary">${t("admin.noProjects")}</div>`}
   <div class="row g-2 mt-1"><div class="col-2"><input id="p_key" class="form-control" placeholder="KEY"></div><div class="col"><input id="p_name" class="form-control" placeholder="${t("admin.newProject")}"></div>
   <div class="col-auto"><button class="btn btn-primary" data-act="addproject">+ ${t("nav.project")}</button></div></div></div></div>`;
}
const roleOpts=sel=>roles.map(r=>`<option value="${esc(r.name)}" ${r.name===sel?"selected":""}>${esc(r.name)}</option>`).join("");
function adminUsersHtml(){
  const q=(window.ufilter||"").toLowerCase();
  const list=users.filter(u=>!q||(u.name+" "+u.fullName+" "+u.email).toLowerCase().includes(q));
  return `<div class="card mb-3"><div class="card-header"><h3 class="card-title">${t("admin.users")} <span class="badge bg-secondary-lt ms-1">${users.filter(u=>u.active).length}/${users.length}</span></h3>
   <div class="ms-auto"><input id="u_filter" class="form-control form-control-sm" style="width:220px" placeholder="${t("user.filterPh")}" value="${esc(window.ufilter||"")}"></div></div>
   <div class="table-responsive"><table class="table card-table table-vcenter table-hover"><thead><tr><th>${t("user.login")}</th><th>${t("user.fullName")}</th><th>${t("user.email")}</th><th>${t("admin.role")}</th><th>${t("user.status")}</th><th class="text-center">${t("user.openIssuesShort")}</th><th></th></tr></thead><tbody>
   ${list.map(u=>`<tr class="${u.active?"":"text-secondary"}"><td><b>${esc(u.name)}</b>${u.name===me.name?` <span class="badge bg-blue-lt">${t("admin.you")}</span>`:""}</td>
    <td>${esc(u.fullName)}</td><td>${u.email?`<a href="mailto:${esc(u.email)}">${esc(u.email)}</a>`:""}</td>
    <td><select class="form-select form-select-sm w-auto" data-role-of="${u.id}" ${u.name===me.name?"disabled":""}>${roleOpts(u.role)}</select></td>
    <td>${u.active?`<span class="badge bg-green-lt">${t("user.activeShort")}</span>`:`<span class="badge bg-secondary-lt">${t("user.inactive")}</span>`}</td>
    <td class="text-center">${u.openIssues?`<span class="badge bg-blue-lt">${u.openIssues}</span>`:`<span class="text-secondary">0</span>`}</td>
    <td class="text-end text-nowrap"><button class="btn btn-sm" data-act="edituser" data-id="${u.id}">${t("common.edit")}</button>
    <button class="btn btn-sm btn-outline-danger" data-act="deluser" data-id="${u.id}" data-confirm="1" ${u.name===me.name?"disabled":""} title="${u.openIssues?t("user.deleteHint"):""}">×</button></td></tr>`).join("")
    ||`<tr><td colspan="7" class="text-secondary">${t("search.none")}</td></tr>`}</tbody></table></div>
   <div class="card-body border-top"><div class="subheader mb-2">${t("user.new")}</div><div class="row g-2">
    <div class="col-md-2"><input id="u_name" class="form-control" placeholder="${t("user.login")}" autocomplete="off"></div>
    <div class="col-md-3"><input id="u_full" class="form-control" placeholder="${t("user.fullName")}"></div>
    <div class="col-md-3"><input id="u_mail" type="email" class="form-control" placeholder="${t("user.email")}"></div>
    <div class="col-md-2"><input id="u_pw" type="password" class="form-control" placeholder="${t("admin.pwMin")}" autocomplete="new-password"></div>
    <div class="col-auto"><select id="u_role" class="form-select">${roleOpts("user")}</select></div>
    <div class="col-auto"><button class="btn btn-primary" data-act="adduser">${t("admin.create")}</button></div></div></div></div>`;
}
// ---- User dialog: profile, status, password, open issues and reassignment
async function openUser(id){
  const u=users.find(x=>x.id==id);if(!u)return;
  $("u_id").value=u.id;$("udlgTitle").textContent=u.name;
  $("ue_full").value=u.fullName||"";$("ue_mail").value=u.email||"";$("ue_active").checked=u.active;$("ue_pw").value="";$("ue_err").textContent="";
  $("ue_active").disabled=u.name===me.name;
  $("ue_role").innerHTML=roleOpts(u.role);$("ue_role").disabled=u.name===me.name;
  $("ue_to").innerHTML=people.filter(p=>p.name!==u.name).map(p=>`<option value="${esc(p.name)}">${esc(plabel(p.name))}</option>`).join("");
  $("ue_issues").innerHTML=`<div class="text-secondary">…</div>`;
  bootstrap.Modal.getOrCreateInstance($("udlg")).show();
  await loadUserIssues(u);
}
async function loadUserIssues(u){
  try{
    const list=await api("GET",`/api/users/${u.id}/issues`);
    $("ue_issues").innerHTML=list.length?`<div class="list-group list-group-flush border rounded" style="max-height:220px;overflow:auto">${list.map(i=>{const p=projects.find(x=>x.id===i.projectId);
      return `<a href="#" class="list-group-item list-group-item-action py-1" data-uissue="${i.id}" data-proj="${i.projectId}"><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> <b>${esc(i.key)}</b> ${esc(i.title)}
       <span class="float-end small"><span class="badge ${SCOL[i.status]} text-white">${slabel(i.status)}</span> ${i.dueDate?"📅 "+esc(i.dueDate):""} <span class="text-secondary">${esc(p?p.key:"")}</span></span></a>`}).join("")}</div>`
      :`<div class="text-secondary">${t("user.noOpenIssues")}</div>`;
    $("ue_reassign").disabled=!list.length;
  }catch(e){$("ue_issues").textContent=e.message}
}
$("ue_issues").onclick=e=>{const a=e.target.closest("[data-uissue]");if(!a)return;e.preventDefault();
  bootstrap.Modal.getOrCreateInstance($("udlg")).hide();openIssue(+a.dataset.uissue,+a.dataset.proj)};
$("ue_save").onclick=async()=>{
  const id=$("u_id").value,u=users.find(x=>x.id==id);
  try{
    await api("PUT","/api/users/"+id,{fullName:$("ue_full").value,email:$("ue_mail").value,active:$("ue_active").checked});
    if(u&&$("ue_role").value!==u.role&&!$("ue_role").disabled)await api("PUT",`/api/users/${id}/role`,{role:$("ue_role").value});
    bootstrap.Modal.getOrCreateInstance($("udlg")).hide();note(t("msg.userSaved"));reload();
  }catch(e){$("ue_err").textContent=e.message}
};
$("ue_pwset").onclick=async()=>{
  try{await api("POST",`/api/users/${$("u_id").value}/password`,{password:$("ue_pw").value});$("ue_pw").value="";$("ue_err").textContent="";note(t("msg.pwSet"))}
  catch(e){$("ue_err").textContent=e.message}
};
$("ue_reassign").onclick=async()=>{
  const u=users.find(x=>x.id==$("u_id").value);
  try{const r=await api("POST",`/api/users/${u.id}/reassign`,{to:$("ue_to").value});note(t("msg.reassigned",r.moved,plabel($("ue_to").value)));
    users=await api("GET","/api/users");await loadUserIssues(u);reload()}
  catch(e){$("ue_err").textContent=e.message}
};
function adminRolesHtml(){
  const head=`<tr><th>${t("admin.permission")}</th>${roles.map(r=>`<th>${esc(r.name)}${r.builtin?` <span class="text-secondary small">●</span>`:""}</th>`).join("")}</tr>`;
  const groups={};perms.forEach(p=>{const g=p.split(".")[0];(groups[g]=groups[g]||[]).push(p)});
  const rows=Object.entries(groups).map(([g,list])=>`<tr class="table-light"><td colspan="${roles.length+1}" class="fw-bold small text-uppercase">${t("permgroup."+g)}</td></tr>`+list.map(p=>`<tr><td><div>${t("perm."+p)}</div><code class="small text-secondary">${p}</code></td>${roles.map(r=>
    `<td><input type="checkbox" class="form-check-input" data-rp="${r.id}" value="${p}" ${r.permissions.includes(p)||r.name==="admin"?"checked":""} ${r.name==="admin"?"disabled":""}></td>`).join("")}</tr>`).join("")).join("");
  const desc=roles.map(r=>`<tr><td><b>${esc(r.name)}</b>${r.builtin?` <span class="badge bg-secondary-lt">${t("admin.builtin")}</span>`:""}</td>
    <td><input id="rd_${r.id}" class="form-control form-control-sm" value="${esc(r.description)}"></td>
    <td class="text-end text-nowrap"><button class="btn btn-sm btn-primary" data-act="saverole" data-id="${r.id}">${t("common.save")}</button>
    ${r.builtin?"":`<button class="btn btn-sm btn-outline-danger" data-act="delrole" data-id="${r.id}" data-confirm="1">×</button>`}</td></tr>`).join("");
  return `<div class="card mb-3"><div class="card-header"><h3 class="card-title">${t("admin.roles")}</h3></div>
    <div class="card-body pb-0 text-secondary small">${t("admin.rolesHint")}</div>
    <div class="table-responsive"><table class="table card-table table-vcenter"><thead><tr><th>${t("admin.role")}</th><th>${t("admin.description")}</th><th></th></tr></thead><tbody>${desc}</tbody></table></div>
    <div class="card-body"><div class="row g-2"><div class="col-md-3"><input id="r_name" class="form-control" placeholder="${t("admin.roleNamePh")}"></div>
     <div class="col"><input id="r_desc" class="form-control" placeholder="${t("admin.description")}"></div>
     <div class="col-auto"><select id="r_copy" class="form-select"><option value="">${t("admin.copyNone")}</option>${roles.map(r=>`<option value="${r.id}">${t("admin.copyFrom")} ${esc(r.name)}</option>`).join("")}</select></div>
     <div class="col-auto"><button class="btn btn-primary" data-act="addrole">+ ${t("admin.role")}</button></div></div></div></div>
   <div class="card mb-3"><div class="card-header"><h3 class="card-title">${t("admin.matrix")}</h3></div>
    <div class="table-responsive"><table class="table table-sm card-table perm-grid"><thead>${head}</thead><tbody>${rows}</tbody></table></div></div>`;
}
const rolePerms=id=>[...document.querySelectorAll(`[data-rp="${id}"]`)].filter(c=>c.checked).map(c=>c.value);

// ---- Files (project files and attachments)
async function loadFiles(){files=await api("GET",`/api/projects/${pid}/files`)}
const fmtSize=n=>n<1024?n+" B":n<1048576?(n/1024).toFixed(1)+" KB":(n/1048576).toFixed(1)+" MB";
const fileIcon=a=>/^image\//.test(a.contentType)?"🖼️":/pdf/.test(a.contentType)?"📕":/sheet|csv/.test(a.contentType)?"📊":/zip/.test(a.contentType)?"🗜️":/text|json|markdown/.test(a.contentType)?"📄":"📎";
const inlineOk=a=>["image/png","image/jpeg","image/gif","image/webp","application/pdf","text/plain"].includes(a.contentType);
function fileRow(a,withIssue){
  const iss=a.issueId&&issues.find(i=>i.id===a.issueId);
  return `<tr><td><span class="file-ico">${fileIcon(a)}</span> <a href="/api/files/${a.id}" download>${esc(a.name)}</a></td>
   ${withIssue?`<td>${iss?`<a href="#" data-issue="${iss.id}">${esc(iss.key)}</a>`:`<span class="text-secondary">${a.issueId?"–":t("files.project")}</span>`}</td>`:""}
   <td class="text-nowrap">${fmtSize(a.size)}</td><td>${esc(a.uploadedBy)}</td><td class="text-nowrap small text-secondary">${esc(a.created)}</td>
   <td class="text-end text-nowrap">${inlineOk(a)?`<a class="btn btn-sm" href="/api/files/${a.id}?inline=1" target="_blank" rel="noopener">${t("files.open")}</a>`:""}
    ${can("file.delete")?`<button class="btn btn-sm btn-outline-danger" data-act="delfile" data-id="${a.id}" data-confirm="1">×</button>`:""}</td></tr>`;
}
let fileFilter="all";
function filesHtml(){
  if(!pid)return noProject();
  const list=files.filter(a=>fileFilter==="all"||(fileFilter==="project"?!a.issueId:!!a.issueId));
  const total=files.reduce((s,a)=>s+a.size,0);
  return `${can("file.upload")?`<div class="card mb-3"><div class="card-body"><div id="dropzone" class="dropzone mb-2">${t("files.drop",me.maxUploadMB)}</div>
    <div class="input-group"><input type="file" id="pf_file" class="form-control" multiple><button class="btn btn-primary" data-act="upfiles">${t("files.upload")}</button></div>
    <div id="up_msg" class="small text-secondary mt-2"></div></div></div>`:""}
   <div class="card"><div class="card-header"><h3 class="card-title">${t("view.files")}</h3>
    <div class="ms-auto d-flex gap-2 align-items-center"><span class="text-secondary small">${t("files.usage",files.length,fmtSize(total))}</span>
     <select id="ff_sel" class="form-select form-select-sm w-auto">${opts([["all",t("files.all")],["project",t("files.projectOnly")],["issues",t("files.issuesOnly")]],fileFilter)}</select></div></div>
    <div class="table-responsive"><table class="table card-table table-vcenter"><thead><tr><th>${t("files.name")}</th><th>Issue</th><th>${t("files.size")}</th><th>${t("files.by")}</th><th>${t("files.date")}</th><th></th></tr></thead>
    <tbody>${list.map(a=>fileRow(a,true)).join("")||`<tr><td colspan="6" class="text-secondary">${t("files.none")}</td></tr>`}</tbody></table></div></div>`;
}
async function uploadFiles(fileList,issueId,msgEl){
  const arr=[...fileList];if(!arr.length)return 0;
  let ok=0;
  for(const f of arr){
    if(f.size>me.maxUploadMB*1048576){flash(t("err.fileTooLarge",f.name,me.maxUploadMB));continue}
    if(msgEl)msgEl.textContent=t("files.uploading",f.name);
    const fd=new FormData();fd.append("file",f,f.name);if(issueId)fd.append("issue",String(issueId));
    try{await apiRaw(`/api/projects/${pid}/files`,{method:"POST",body:fd});ok++}catch(e){flash(e)}
  }
  if(msgEl)msgEl.textContent=t("files.uploaded",ok);
  return ok;
}

// ---- Render
function render(){
  if(!me)return;
  document.querySelectorAll("#nav [data-view]").forEach(b=>b.classList.toggle("active",b.dataset.view===view));
  const filterable=view==="board"||view==="backlog";
  $("fbar").style.display=filterable&&pid?"":"none";
  $("fl_info").textContent=filterable&&issues.some(i=>!match(i))?t("filter.info",issues.filter(match).length,issues.length):"";
  $("main").innerHTML=view==="board"?boardHtml():view==="backlog"?backlogHtml():view==="search"?searchHtml():view==="epics"?epicsHtml()
    :view==="dashboard"?dashHtml():view==="transfer"?transferHtml():view==="files"?filesHtml():view==="gantt"?ganttHtml():adminHtml();
  if(view==="gantt")ganttAfterRender();
  document.querySelectorAll(".card[draggable]").forEach(c=>c.ondragstart=()=>dragId=+c.dataset.issue);
  document.querySelectorAll(".kcol[data-status]").forEach(c=>{
    c.ondragover=e=>{e.preventDefault();c.classList.add("over")};
    c.ondragleave=()=>c.classList.remove("over");
    c.ondrop=async e=>{e.preventDefault();c.classList.remove("over");
      const i=issues.find(x=>x.id===dragId);if(!i||i.status===c.dataset.status)return;
      try{await api("PUT",`/api/issues/${i.id}/status`,{status:c.dataset.status});reload()}catch(err){flash(err)}};
  });
  const dz=$("dropzone");
  if(dz){
    dz.ondragover=e=>{e.preventDefault();dz.classList.add("over")};
    dz.ondragleave=()=>dz.classList.remove("over");
    dz.ondrop=async e=>{e.preventDefault();dz.classList.remove("over");if(await uploadFiles(e.dataTransfer.files,0,$("up_msg")))reload()};
  }
}
$("main").onclick=async e=>{
  const tg=e.target.closest("[data-act],[data-issue],[data-hit]");if(!tg)return;
  if(tg.tagName==="A")e.preventDefault();
  if(tg.dataset.hit)return openIssue(+tg.dataset.hit,+tg.dataset.proj);
  if(tg.dataset.issue)return openDlg(issues.find(i=>i.id==tg.dataset.issue));
  if(tg.dataset.confirm&&!tg.dataset.sure){tg.dataset.sure="1";tg.textContent=t("common.reallyDelete");return}
  const a=tg.dataset.act,id=tg.dataset.id,v=x=>$(x).value;
  try{
    if(a==="admintab"){adminTab=id;return render()}
    if(a==="resetpw"){await api("POST",`/api/users/${id}/password`,{password:v("rp_"+id)});$("rp_"+id).value="";return note(t("msg.pwSet"))}
    if(a==="addepic"){await api("POST",`/api/projects/${pid}/epics`,{name:v("e_name"),color:v("e_color")})}
    if(a==="saveepic"){await api("PUT","/api/epics/"+id,{name:v("en_"+id),description:v("ed_"+id),color:v("ec_"+id),status:v("es_"+id)})}
    if(a==="delepic"){await api("DELETE","/api/epics/"+id)}
    if(a==="printrep"){doPrint(reportHtml($("p_rep").value,+$("p_sprint").value,$("p_flt").checked));return}
    if(a==="dosearch")return doSearch();
    if(a==="export")return doExport();
    if(a==="xdl")return xDownload();
    if(a==="xcopy")return xCopy();
    if(a==="xsave")return xSave();
    if(a==="import")return doImport();
    if(a==="upfiles"){if(await uploadFiles($("pf_file").files,0,$("up_msg")))reload();return}
    if(a==="delfile"){await api("DELETE","/api/files/"+id);return reload()}
    if(a==="renproject"){await api("PUT","/api/projects/"+id,{name:v("pn_"+id)});return boot()}
    if(a==="delproject"){await api("DELETE","/api/projects/"+id);if(+id===pid)pid=0;return boot()}
    if(a==="addboard"){await api("POST",`/api/projects/${id}/boards`,{name:v("nb_"+id),type:v("nbt_"+id)});return boot()}
    if(a==="saveboard"){await api("PUT","/api/boards/"+id,{name:v("bn_"+id),type:v("bt_"+id)});return boot()}
    if(a==="delboard"){await api("DELETE","/api/boards/"+id);return boot()}
    if(a==="start")await api("POST",`/api/sprints/${id}/start`);
    if(a==="complete")await api("POST",`/api/sprints/${id}/complete`);
    if(a==="newsprint")await api("POST",`/api/projects/${pid}/sprints`,{name:v("spname")});
    if(a==="adduser"){await api("POST","/api/users",{name:v("u_name"),password:v("u_pw"),role:v("u_role"),fullName:v("u_full"),email:v("u_mail")});note(t("msg.userCreated"))}
    if(a==="edituser")return openUser(id);
    if(a==="gzoom"){gzoom=id;localStorage.setItem("gzoom",id);return render()}
    if(a==="gtoday")return ganttScrollToday(true);
    if(a==="gplan"){const d=todayIso();await api("PUT",`/api/issues/${id}/schedule`,{startDate:d,dueDate:addDays(d,Math.max(1,(issues.find(x=>x.id==id)||{}).points||3))})}
    if(a==="deluser")await api("DELETE","/api/users/"+id);
    if(a==="addproject"){await api("POST","/api/projects",{key:v("p_key"),name:v("p_name")});return boot()}
    if(a==="addrole"){const src=roles.find(r=>String(r.id)===v("r_copy"));
      await api("POST","/api/roles",{name:v("r_name"),description:v("r_desc"),permissions:src?src.permissions:[]});note(t("msg.roleSaved"))}
    if(a==="saverole"){await api("PUT","/api/roles/"+id,{description:v("rd_"+id),permissions:roles.find(r=>r.id==id).name==="admin"?perms:rolePerms(id)});note(t("msg.roleSaved"))}
    if(a==="delrole")await api("DELETE","/api/roles/"+id);
    reload();
  }catch(err){flash(err)}
};
$("main").addEventListener("change",async e=>{
  const sel=e.target.closest("[data-role-of]");
  if(sel){try{await api("PUT",`/api/users/${sel.dataset.roleOf}/role`,{role:sel.value});note(t("msg.roleChanged"));reload()}catch(err){flash(err);reload()}return}
  if(e.target.id==="ff_sel"){fileFilter=e.target.value;render()}
  if(e.target.id==="g_group"){ggroup=e.target.value;localStorage.setItem("ggroup",ggroup);render()}
  if(e.target.id==="g_done"){gdone=e.target.checked;render()}
  if(e.target.id==="g_flt"){gflt=e.target.checked;render()}
});
$("nav").onclick=e=>{const b=e.target.closest("[data-view]");if(!b)return;e.preventDefault();
  view=b.dataset.view;localStorage.setItem("view",view);if(view==="gantt")gScrolled=false;if(mobile())toggleLeft(true);reload()};
$("proj").onchange=()=>{pid=+$("proj").value;localStorage.setItem("pid",pid);fillSelects();reload()};
$("brd").onchange=()=>{bid=+$("brd").value;render()};
$("new").onclick=()=>{if(!pid)return flash(t("common.noProject"));openDlg()};
$("logout").onclick=async()=>{clearInterval(poll);await api("POST","/api/logout");me=null;show(true)};
$("l_go").onclick=async()=>{
  try{await api("POST","/api/login",{name:$("l_name").value,password:$("l_pw").value});$("l_pw").value="";$("l_err").textContent="";boot()}
  catch(e){$("l_err").textContent=e.message}
};
$("l_pw").onkeydown=e=>{if(e.key==="Enter")$("l_go").click()};

// ---- Search (header)
let stimer=null;
const sres=$("sres");
$("q").oninput=()=>{
  clearTimeout(stimer);
  const v=$("q").value.trim();
  if(v.length<2){sres.style.display="none";return}
  stimer=setTimeout(async()=>{
    try{
      const hits=await api("GET","/api/search?q="+encodeURIComponent(v));
      sres.innerHTML=hits.map(i=>{const p=projects.find(x=>x.id===i.projectId);
        return `<a href="#" class="list-group-item list-group-item-action" data-hit="${i.id}" data-proj="${i.projectId}"><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> <b>${esc(i.key)}</b> ${esc(i.title)} <span class="text-secondary small">${esc(p?p.name:"")}</span></a>`}).join("")
        ||`<div class="list-group-item text-secondary">${t("search.none")}</div>`;
      sres.innerHTML+=`<a href="#" class="list-group-item text-primary" data-all="1">${t("search.all")}</a>`;
      sres.style.display="";
    }catch(e){}
  },250);
};
sres.onclick=e=>{
  if(e.target.closest("[data-all]")){e.preventDefault();const v=$("q").value.trim();sres.style.display="none";$("q").value="";return gotoSearch(v)}
  const a=e.target.closest("[data-hit]");if(!a)return;e.preventDefault();
  sres.style.display="none";$("q").value="";openIssue(+a.dataset.hit,+a.dataset.proj)};
document.addEventListener("click",e=>{if(!e.target.closest("#sbox"))sres.style.display="none"});
$("q").onkeydown=e=>{if(e.key==="Enter"){e.preventDefault();const v=$("q").value.trim();sres.style.display="none";$("q").value="";gotoSearch(v)}};
document.addEventListener("keydown",e=>{
  if(e.key==="/"&&!/INPUT|TEXTAREA|SELECT/.test(document.activeElement.tagName)){e.preventDefault();$("q").focus()}
  if(e.key==="Escape"){sres.style.display="none";$("q").blur()}
});
["fl_q","fl_type","fl_prio","fl_status","fl_ass","fl_epic"].forEach(id=>$(id).oninput=()=>{
  flt.q=$("fl_q").value.trim().toLowerCase();flt.type=$("fl_type").value;flt.prio=$("fl_prio").value;
  flt.status=$("fl_status").value;flt.ass=$("fl_ass").value;flt.epic=$("fl_epic").value;render()});
$("fl_reset").onclick=()=>{Object.keys(flt).forEach(k=>flt[k]="");
  ["fl_q","fl_type","fl_prio","fl_status"].forEach(id=>$(id).value="");$("fl_ass").value="";$("fl_epic").value="";render()};

// ---- Search across all projects
let sq={q:"",project:"0",type:"",prio:"",status:"",ass:"",comments:false}, hits=[], searched=false;
const opts=(list,cur)=>list.map(([v,l])=>`<option value="${v}" ${String(cur)===String(v)?"selected":""}>${l}</option>`).join("");
function searchHtml(){
  return `<div class="card mb-3"><div class="card-body"><div class="row g-2">
   <div class="col-md-4"><input id="s_q" class="form-control" placeholder="${t("search.ph")}" value="${esc(sq.q)}"></div>
   <div class="col-md-2"><select id="s_proj" class="form-select">${opts([["0",t("search.allProjects")],...projects.map(p=>[p.id,esc(p.key)])],sq.project)}</select></div>
   <div class="col-md-2"><select id="s_type" class="form-select">${opts([["",t("search.allTypes")],...TYPES.map(x=>[x,tlabel(x)])],sq.type)}</select></div>
   <div class="col-md-2"><select id="s_prio" class="form-select">${opts([["",t("search.allPrios")],["low","low"],["medium","medium"],["high","high"]],sq.prio)}</select></div>
   <div class="col-md-2"><select id="s_status" class="form-select">${opts([["",t("search.allStatus")],...["todo","inprogress","done"].map(s=>[s,slabel(s)])],sq.status)}</select></div>
   <div class="col-md-3"><input id="s_ass" class="form-control" placeholder="${t("issue.assignee")}" value="${esc(sq.ass)}"></div>
   <div class="col-md-3 d-flex align-items-center"><label class="form-check m-0"><input type="checkbox" id="s_com" class="form-check-input" ${sq.comments?"checked":""}><span class="form-check-label">${t("search.inComments")}</span></label></div>
   <div class="col-md-2"><button class="btn btn-primary w-100" data-act="dosearch">${t("search.go")}</button></div>
  </div></div></div><div id="shits">${hitsHtml()}</div>`;
}
function hitsHtml(){
  if(!searched)return `<div class="text-secondary">${t("search.hint")}</div>`;
  const rows=hits.map(i=>{const p=projects.find(x=>x.id===i.projectId);
    return `<tr data-hit="${i.id}" data-proj="${i.projectId}" style="cursor:pointer"><td><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> <b>${esc(i.key)}</b></td><td>${esc(i.title)}</td><td>${esc(p?p.name:"")}</td>
     <td><span class="badge ${PRIO[i.priority]} text-white">${i.priority}</span></td><td>${slabel(i.status)}</td><td>${esc(i.assignee)}</td></tr>`}).join("");
  return `<div class="card"><div class="card-header"><h3 class="card-title">${t("search.hits",hits.length)}</h3></div><div class="table-responsive">
   <table class="table table-vcenter card-table table-hover"><thead><tr><th>Issue</th><th>${t("issue.title")}</th><th>${t("nav.project")}</th><th>${t("issue.priority")}</th><th>Status</th><th>${t("issue.assignee")}</th></tr></thead>
   <tbody>${rows||`<tr><td colspan="6" class="text-secondary">${t("search.none")}</td></tr>`}</tbody></table></div></div>`;
}
async function doSearch(){
  const g=id=>$(id)?$(id).value:"";
  sq={q:g("s_q").trim(),project:g("s_proj")||"0",type:g("s_type"),prio:g("s_prio"),status:g("s_status"),ass:g("s_ass").trim(),comments:$("s_com")?$("s_com").checked:false};
  const u=new URLSearchParams({q:sq.q,project:sq.project,type:sq.type,priority:sq.prio,status:sq.status,assignee:sq.ass,comments:sq.comments?"1":"0",limit:"100"});
  try{hits=await api("GET","/api/search?"+u);searched=true;$("shits").innerHTML=hitsHtml()}catch(e){flash(e)}
}
function gotoSearch(q){sq.q=q;view="search";render();doSearch()}
$("main").addEventListener("input",e=>{if(e.target.id==="u_filter"){window.ufilter=e.target.value;const pos=e.target.selectionStart;render();const el=$("u_filter");el.focus();el.setSelectionRange(pos,pos)}});
$("main").onkeydown=e=>{if(e.key==="Enter"&&e.target.id&&e.target.id.startsWith("s_")&&e.target.type!=="checkbox")doSearch()};

// ---- Links
const LDIR=(out,type)=>t("link."+(out?type:{blocks:"blocked_by",relates:"relates",duplicates:"duplicated_by"}[type]));
const LMAP={blocks:["blocks",false],blocked_by:["blocks",true],relates:["relates",false],duplicates:["duplicates",false],duplicated_by:["duplicates",true]};
function renderLinks(){
  if(!cur||!cur.id){$("lbox").style.display="none";return}
  $("lbox").style.display="";
  const mine=links.filter(l=>l.fromId===cur.id||l.toId===cur.id);
  $("llist").innerHTML=mine.map(l=>{
    const out=l.fromId===cur.id,o=issues.find(x=>x.id===(out?l.toId:l.fromId));
    return `<div class="d-flex align-items-center mb-1"><span class="text-secondary me-2">${LDIR(out,l.type)}</span>
     ${o?`<a href="#" data-lissue="${o.id}">${esc(o.key)} ${esc(o.title)}</a> <span class="badge ${SCOL[o.status]} text-white ms-2">${slabel(o.status)}</span>`:`(${t("common.deleted")})`}
     ${can("link.manage")?`<button class="btn btn-sm btn-outline-danger ms-auto" data-ldel="${l.id}">×</button>`:""}</div>`}).join("")||`<div class="text-secondary">${t("issue.noLinks")}</div>`;
  $("l_to").innerHTML=issues.filter(x=>x.id!==cur.id).map(x=>`<option value="${x.id}">${esc(x.key)} ${esc(x.title)}</option>`).join("");
}
async function refreshLinks(){links=await api("GET",`/api/projects/${pid}/links`);renderLinks();render()}
$("llist").onclick=async e=>{
  const del=e.target.closest("[data-ldel]");
  if(del){try{await api("DELETE","/api/links/"+del.dataset.ldel);await refreshLinks()}catch(err){$("err").textContent=err.message}return}
  const a=e.target.closest("[data-lissue]");
  if(a){e.preventDefault();const x=issues.find(i=>i.id==a.dataset.lissue);if(x)openDlg(x)}
};
$("l_add").onclick=async()=>{
  const to=+$("l_to").value;if(!to||!cur||!cur.id)return;
  const [ty,inv]=LMAP[$("l_type").value];
  try{await api("POST",`/api/issues/${inv?to:cur.id}/links`,{toId:inv?cur.id:to,type:ty});$("err").textContent="";await refreshLinks()}
  catch(err){$("err").textContent=err.message}
};

// ---- Attachments in the issue dialog
async function renderAttachments(){
  if(!cur||!can("file.view")){$("abox").style.display="none";return}
  $("abox").style.display="";
  $("a_up").style.display=cur.id?"":"none";
  if(!cur.id){
    $("abox").style.display=can("file.upload")?"":"none";
    $("alist").innerHTML=`<div class="text-secondary small">${t("files.withNew")}</div>`;return}
  try{
    const list=await api("GET",`/api/projects/${pid}/files?issue=${cur.id}`);
    $("alist").innerHTML=list.length?`<table class="table table-sm mb-0"><tbody>${list.map(a=>fileRow(a,false)).join("")}</tbody></table>`:`<div class="text-secondary">${t("files.noneIssue")}</div>`;
  }catch(e){$("alist").textContent=e.message}
}
$("alist").onclick=async e=>{
  const b=e.target.closest("[data-act='delfile']");if(!b)return;
  if(!b.dataset.sure){b.dataset.sure="1";b.textContent=t("common.reallyDelete");return}
  try{await api("DELETE","/api/files/"+b.dataset.id);renderAttachments()}catch(err){$("err").textContent=err.message}
};
$("a_up").onclick=async()=>{if(cur&&cur.id&&await uploadFiles($("a_file").files,cur.id,null)){$("a_file").value="";renderAttachments()}};

// ---- Epics
function epicsHtml(){
  if(!pid)return noProject();
  const ed=can("epic.manage");
  const colorSel=(id,c)=>`<select id="${id}" class="form-select form-select-sm w-auto">${COLORS.map(x=>`<option ${x===c?"selected":""}>${x}</option>`).join("")}</select>`;
  const row=i=>`<div class="list-group-item" data-issue="${i.id}"><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> <b>${esc(i.key)}</b> ${esc(i.title)}
    <span class="float-end">${i.points?`<span class="badge bg-blue-lt">${i.points}</span> `:""}<span class="badge ${SCOL[i.status]} text-white">${slabel(i.status)}</span> ${esc(i.assignee)}</span></div>`;
  const card=e=>{
    const es=issues.filter(i=>i.epicId===e.id), done=es.filter(i=>i.status==="done").length;
    const pts=es.reduce((a,i)=>a+i.points,0), dpts=es.filter(i=>i.status==="done").reduce((a,i)=>a+i.points,0);
    const pct=es.length?Math.round(100*done/es.length):0;
    return `<div class="card mb-3"><div class="card-header"><span class="badge bg-${e.color} text-white me-2">${esc(e.key)}</span><h3 class="card-title">${esc(e.name)}</h3>
      ${e.status==="done"?`<span class="badge bg-green text-white ms-2">${t("epic.done")}</span>`:""}<div class="ms-auto text-secondary small">${t("epic.progress",done,es.length,dpts,pts)}</div></div>
     <div class="card-body">${e.description?`<p>${esc(e.description)}</p>`:""}
      <div class="progress progress-sm mb-2"><div class="progress-bar bg-${e.color}" style="width:${pct}%"></div></div>
      ${ed?`<details><summary class="text-secondary small mb-2">${t("epic.edit")}</summary><div class="row g-2">
       <div class="col-md-4"><input id="en_${e.id}" class="form-control form-control-sm" value="${esc(e.name)}"></div>
       <div class="col-md-8"><input id="ed_${e.id}" class="form-control form-control-sm" placeholder="${t("issue.description")}" value="${esc(e.description)}"></div>
       <div class="col-auto">${colorSel("ec_"+e.id,e.color)}</div>
       <div class="col-auto"><select id="es_${e.id}" class="form-select form-select-sm"><option value="open" ${e.status==="open"?"selected":""}>${t("epic.open")}</option><option value="done" ${e.status==="done"?"selected":""}>${t("epic.done")}</option></select></div>
       <div class="col-auto"><button class="btn btn-sm btn-primary" data-act="saveepic" data-id="${e.id}">${t("common.save")}</button>
        <button class="btn btn-sm btn-outline-danger" data-act="delepic" data-id="${e.id}" data-confirm="1">${t("common.delete")}</button></div></div></details>`:""}</div>
     ${es.length?`<div class="list-group list-group-flush">${es.filter(match).map(row).join("")}</div>`:`<div class="card-body pt-0 text-secondary">${t("epic.noIssues")}</div>`}</div>`;
  };
  const loose=issues.filter(i=>!i.epicId||!epicOf(i.epicId)).length;
  return `<div class="card mb-3"><div class="card-body"><div class="row g-2 align-items-center">
   ${ed?`<div class="col-md-5"><input id="e_name" class="form-control" placeholder="${t("epic.newPh")}"></div>
   <div class="col-auto">${colorSel("e_color","blue")}</div>
   <div class="col-auto"><button class="btn btn-primary" data-act="addepic">+ Epic</button></div>`:""}
   <div class="col-auto text-secondary small ms-auto">${t("epic.loose",loose)}</div></div></div></div>
   ${epics.map(card).join("")||`<div class="alert alert-info">${t("epic.none")}</div>`}`;
}

// ---- Timeline (Gantt): bars from start to due date, grouping, dependencies (blocks), drag to move/resize
const DAY=864e5;
const dnum=s=>{const [y,m,d]=s.split("-").map(Number);return Math.round(Date.UTC(y,m-1,d)/DAY)};
const diso=n=>new Date(n*DAY).toISOString().slice(0,10);
const todayIso=()=>{const d=new Date();return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,"0")}-${String(d.getDate()).padStart(2,"0")}`};
const addDays=(s,k)=>diso(dnum(s)+k);
let gzoom=localStorage.getItem("gzoom")||"week", ggroup=localStorage.getItem("ggroup")||"epic", gdone=true, gflt=false, gctx=null, gScrolled=false;
const GPX={day:34,week:16,month:5};
/** Period of an issue in day numbers, or null if it has no date */
function span(i){
  if(!i.startDate&&!i.dueDate)return null;
  const a=dnum(i.startDate||i.dueDate), b=dnum(i.dueDate||i.startDate);
  return {a,b,milestone:!i.startDate&&!!i.dueDate};
}
/** Period of a sprint: actual start/end, otherwise planned 14 days from start */
function sprintSpan(s,items){
  if(s.startedAt&&s.startedAt.length>=10){const a=dnum(s.startedAt.slice(0,10));
    return {a,b:s.endedAt&&s.endedAt.length>=10?dnum(s.endedAt.slice(0,10)):a+13}}
  const sp=items.map(span).filter(Boolean);
  return sp.length?{a:Math.min(...sp.map(x=>x.a)),b:Math.max(...sp.map(x=>x.b))}:null;
}
function ganttHtml(){
  if(!pid)return noProject();
  const ed=can("issue.edit");
  let src=issues.filter(i=>gdone||i.status!=="done");
  if(gflt)src=src.filter(match);
  const dated=src.filter(i=>span(i)), undated=src.filter(i=>!span(i));
  // groups
  let groups;
  if(ggroup==="epic"){
    groups=epics.map(e=>({key:"e"+e.id,title:`<span class="badge bg-${e.color} text-white me-1">${esc(e.key)}</span>${esc(e.name)}`,items:dated.filter(i=>i.epicId===e.id)}))
      .concat([{key:"e0",title:t("filter.noEpic"),items:dated.filter(i=>!epicOf(i.epicId))}]);
  }else if(ggroup==="sprint"){
    groups=sprints.map(s=>({key:"s"+s.id,title:`${esc(s.name)} <span class="text-secondary small">(${stlabel(s.state)})</span>`,items:dated.filter(i=>i.sprintId===s.id),sprint:s}))
      .concat([{key:"s0",title:"Backlog",items:dated.filter(i=>!i.sprintId||!sprints.some(s=>s.id===i.sprintId))}]);
  }else if(ggroup==="assignee"){
    const names=[...new Set(dated.map(i=>i.assignee||""))].sort((a,b)=>pname(a).localeCompare(pname(b)));
    groups=names.map(n=>({key:"a"+n,title:"👤 "+(n?esc(plabel(n)):`<span class="text-danger">${t("common.unassigned")}</span>`),items:dated.filter(i=>(i.assignee||"")===n)}));
  }else groups=[{key:"all",title:"",items:dated,flat:true}];
  groups=groups.filter(g=>g.items.length||(g.sprint&&sprintSpan(g.sprint,[])));
  groups.forEach(g=>g.items.sort((x,y)=>span(x).a-span(y).a||x.id-y.id));
  // visible period
  const today=dnum(todayIso());
  const pts=[today];
  dated.forEach(i=>{const s=span(i);pts.push(s.a,s.b)});
  groups.forEach(g=>{if(g.sprint){const s=sprintSpan(g.sprint,g.items);if(s)pts.push(s.a,s.b)}});
  let min=Math.min(...pts)-3, max=Math.max(...pts)+10;
  if(gzoom==="week"){min-=((new Date(min*DAY).getUTCDay()+6)%7);}         // start on Monday
  if(gzoom==="month"){min=dnum(diso(min).slice(0,8)+"01");max+=20}
  const px=GPX[gzoom], days=max-min+1, W=days*px;
  gctx={min,px,ed};
  // scale
  const locale=LANG==="de"?"de-DE":"en-GB";
  let months="",ticks="";
  for(let d=min;d<=max;d++){
    const dt=new Date(d*DAY), dom=dt.getUTCDate(), wd=dt.getUTCDay();
    if(dom===1||d===min){const end=Math.min(max+1,dnum(diso(d).slice(0,8)+"01")+new Date(Date.UTC(dt.getUTCFullYear(),dt.getUTCMonth()+1,0)).getUTCDate());
      months+=`<div class="m" style="left:${(d-min)*px}px;width:${(end-d)*px}px">${dt.toLocaleDateString(locale,{month:"long",year:"numeric",timeZone:"UTC"})}</div>`}
    if(gzoom==="day")ticks+=`<div class="d ${wd===0||wd===6?"we":""}" style="left:${(d-min)*px}px;width:${px}px">${dom}</div>`;
    else if(gzoom==="week"&&wd===1)ticks+=`<div class="d" style="left:${(d-min)*px}px;width:${7*px}px">${t("gantt.cw")} ${isoWeek(dt)}</div>`;
    else if(gzoom==="month"&&wd===1&&px*7>=30)ticks+=`<div class="d" style="left:${(d-min)*px}px;width:${7*px}px">${dom}.</div>`;
  }
  // weekend shading in the tracks (day/week zoom)
  const off=((new Date(min*DAY).getUTCDay()+1)%7)*px;   // distance to the first Saturday
  const shade=gzoom==="month"?"":`background-image:repeating-linear-gradient(90deg,transparent 0,transparent ${(7*px)-2*px}px,var(--tblr-bg-surface-secondary) ${(7*px)-2*px}px,var(--tblr-bg-surface-secondary) ${7*px}px);background-position:${off-5*px}px 0;`;
  const x=d=>(d-min)*px;
  let rows="",rowIdx=0;
  const barOf=i=>{
    const s=span(i), late=i.status!=="done"&&i.dueDate&&dnum(i.dueDate)<today;
    const tip=`${i.key} ${i.title}\n${t("issue.start")}: ${i.startDate||"–"} · ${t("issue.due")}: ${i.dueDate||"–"}\n${t("issue.responsible")}: ${plabel(i.assignee)}\n${slabel(i.status)}${late?" · "+t("gantt.late"):""}`;
    if(s.milestone)return `<div class="g-ms ${i.status==="done"?"bg-green":"bg-orange"}" style="left:${x(s.a)+px/2-8}px" data-gid="${i.id}" title="${esc(tip)}"></div>`;
    const w=(s.b-s.a+1)*px, wide=w>140;
    return `<div class="g-bar ${i.status} ${late?"late":""} ${ed?"edit":""} ${wide?"wide":""}" style="left:${x(s.a)}px;width:${w}px" data-gid="${i.id}" title="${esc(tip)}">
      ${i.status==="inprogress"?`<div class="prog" style="width:50%"></div>`:""}${ed?`<div class="rz l" data-rz="l"></div><div class="rz r" data-rz="r"></div>`:""}
      <span class="lbl">${esc(i.key)} ${wide?esc(i.title):""}</span></div>`;
  };
  groups.forEach(g=>{
    if(!g.flat){
      let sum="";
      const ss=g.sprint?sprintSpan(g.sprint,g.items):(g.items.length?{a:Math.min(...g.items.map(i=>span(i).a)),b:Math.max(...g.items.map(i=>span(i).b))}:null);
      if(ss)sum=`<div class="g-sum ${g.sprint?"sprint":""}" style="left:${x(ss.a)}px;width:${(ss.b-ss.a+1)*px}px" title="${diso(ss.a)} – ${diso(ss.b)}"></div>`;
      rows+=`<div class="g-row grp"><div class="g-label">${g.title}<span class="who">${g.items.length}</span></div><div class="g-track" style="width:${W}px">${sum}</div></div>`;rowIdx++;
    }
    g.items.forEach(i=>{
      rows+=`<div class="g-row" data-row="${i.id}"><div class="g-label" data-gopen="${i.id}" title="${esc(i.title)}"><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> <b>${esc(i.key)}</b> <span class="text-truncate">${esc(i.title)}</span><span class="who">${esc(pname(i.assignee))}</span></div>
        <div class="g-track" style="width:${W}px;${shade}">${barOf(i)}</div></div>`;rowIdx++;
    });
  });
  const blockedEarly=ganttConflicts(dated);
  const zoomBtns=["day","week","month"].map(z=>`<button class="btn btn-sm ${gzoom===z?"btn-primary":""}" data-act="gzoom" data-id="${z}">${t("gantt."+z)}</button>`).join("");
  return `<div class="card mb-3"><div class="card-body py-2"><div class="d-flex flex-wrap gap-2 align-items-center">
     <div class="btn-group">${zoomBtns}</div>
     <button class="btn btn-sm" data-act="gtoday">${t("gantt.today")}</button>
     <select id="g_group" class="form-select form-select-sm w-auto">${opts([["epic",t("gantt.byEpic")],["sprint",t("gantt.bySprint")],["assignee",t("gantt.byResponsible")],["none",t("gantt.noGroup")]],ggroup)}</select>
     <label class="form-check m-0"><input type="checkbox" id="g_done" class="form-check-input" ${gdone?"checked":""}><span class="form-check-label">${t("gantt.showDone")}</span></label>
     <label class="form-check m-0"><input type="checkbox" id="g_flt" class="form-check-input" ${gflt?"checked":""}><span class="form-check-label">${t("gantt.useFilter")}</span></label>
     <div class="g-legend ms-auto small text-secondary"><span><i style="background:#929dab"></i>${slabel("todo")}</span><span><i class="bg-blue"></i>${slabel("inprogress")}</span><span><i class="bg-green"></i>${slabel("done")}</span><span><i style="outline:2px solid var(--tblr-red)"></i>${t("gantt.late")}</span><span>◆ ${t("gantt.milestone")}</span></div>
   </div>${ed?`<div class="small text-secondary mt-1">${t("gantt.hint")}</div>`:""}</div></div>
   ${blockedEarly.length?`<div class="alert alert-warning py-2">⚠ ${t("gantt.conflicts",blockedEarly.length)} ${blockedEarly.map(c=>`<b>${esc(c)}</b>`).join(", ")}</div>`:""}
   ${dated.length?`<div class="g-wrap" id="gwrap" style="--g-label:300px"><div class="g-grid" style="width:${W+300}px">
     <div class="g-head"><div class="g-corner">${t("gantt.issue")}</div><div class="g-scale" style="width:${W}px">${months}${ticks}</div></div>
     <div id="gbody" style="position:relative">${rows}
      <div class="g-today" style="left:${300+x(today)+px/2}px" title="${t("gantt.today")}"></div>
      <svg class="g-links" id="glinks"></svg></div></div></div>`
     :`<div class="alert alert-info">${t("gantt.empty")}</div>`}
   <div class="card mt-3"><div class="card-header"><h3 class="card-title">${t("gantt.unscheduled")} <span class="badge bg-secondary-lt ms-1">${undated.length}</span></h3></div>
    <div class="list-group list-group-flush">${undated.map(i=>`<div class="list-group-item d-flex align-items-center gap-2"><span data-issue="${i.id}" style="cursor:pointer"><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> <b>${esc(i.key)}</b> ${esc(i.title)}</span>
      <span class="ms-auto text-secondary small">👤 ${esc(pname(i.assignee))}</span>${ed?`<button class="btn btn-sm" data-act="gplan" data-id="${i.id}">${t("gantt.planToday")}</button>`:""}</div>`).join("")
      ||`<div class="list-group-item text-secondary">${t("gantt.allPlanned")}</div>`}</div></div>`;
}
function isoWeek(dt){const d=new Date(Date.UTC(dt.getUTCFullYear(),dt.getUTCMonth(),dt.getUTCDate()));const n=(d.getUTCDay()+6)%7;d.setUTCDate(d.getUTCDate()-n+3);
  const f=new Date(Date.UTC(d.getUTCFullYear(),0,4));return 1+Math.round(((d-f)/DAY-3+((f.getUTCDay()+6)%7))/7)}
/** Issues that start before the issue blocking them is due */
function ganttConflicts(dated){
  const out=[];
  links.filter(l=>l.type==="blocks").forEach(l=>{
    const a=dated.find(i=>i.id===l.fromId), b=dated.find(i=>i.id===l.toId);
    if(a&&b&&a.status!=="done"&&span(b).a<=span(a).b)out.push(`${a.key} → ${b.key}`);
  });
  return out;
}
function ganttAfterRender(){
  const body=$("gbody");if(!body)return;
  // dependency arrows (blocks): end of the blocking bar -> start of the blocked bar
  const svg=$("glinks"), br=body.getBoundingClientRect();
  svg.setAttribute("width",body.scrollWidth);svg.setAttribute("height",body.scrollHeight);
  let paths=`<defs><marker id="garr" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8 z" fill="var(--tblr-secondary)"/></marker>
    <marker id="garr2" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8 z" fill="var(--tblr-red)"/></marker></defs>`;
  links.filter(l=>l.type==="blocks").forEach(l=>{
    const a=body.querySelector(`[data-gid="${l.fromId}"]`), b=body.querySelector(`[data-gid="${l.toId}"]`);if(!a||!b)return;
    const ra=a.getBoundingClientRect(), rb=b.getBoundingClientRect();
    const x1=ra.right-br.left, y1=ra.top+ra.height/2-br.top, x2=rb.left-br.left, y2=rb.top+rb.height/2-br.top;
    const bad=x2<x1, mid=Math.max(x1+8,Math.min(x2-8,x1+12));
    const d=bad?`M${x1},${y1} h8 V${(y1+y2)/2} H${x2-10} V${y2} H${x2}`:`M${x1},${y1} H${mid} V${y2} H${x2}`;
    paths+=`<path d="${d}" fill="none" stroke="${bad?"var(--tblr-red)":"var(--tblr-secondary)"}" stroke-width="1.4" ${bad?'stroke-dasharray="4 3"':""} marker-end="url(#${bad?"garr2":"garr"})"/>`;
  });
  svg.innerHTML=paths;
  if(!gScrolled){gScrolled=true;ganttScrollToday(false)}
}
function ganttScrollToday(smooth){
  const w=$("gwrap");if(!w||!gctx)return;
  const xt=(dnum(todayIso())-gctx.min)*gctx.px;
  w.scrollTo({left:Math.max(0,xt-200),behavior:smooth?"smooth":"auto"});
}
// drag & drop: move the bar, or resize at the left/right edge; a click without movement opens the issue
let gdrag=null;
$("main").addEventListener("mousedown",e=>{
  const bar=e.target.closest(".g-bar,.g-ms");if(!bar||!gctx)return;
  const i=issues.find(x=>x.id==bar.dataset.gid);if(!i)return;
  e.preventDefault();
  const mode=!gctx.ed||bar.classList.contains("g-ms")?"click":(e.target.dataset.rz==="l"?"start":e.target.dataset.rz==="r"?"end":"move");
  gdrag={bar,i,mode,x0:e.clientX,left:parseFloat(bar.style.left),width:parseFloat(bar.style.width)||0,moved:0};
});
document.addEventListener("mousemove",e=>{
  if(!gdrag||gdrag.mode==="click")return;
  const k=Math.round((e.clientX-gdrag.x0)/gctx.px);gdrag.moved=k;
  const px=gctx.px,b=gdrag.bar;
  if(gdrag.mode==="move")b.style.left=(gdrag.left+k*px)+"px";
  else if(gdrag.mode==="end")b.style.width=Math.max(px,gdrag.width+k*px)+"px";
  else{const k2=Math.min(k,Math.round(gdrag.width/px)-1);b.style.left=(gdrag.left+k2*px)+"px";b.style.width=(gdrag.width-k2*px)+"px"}
});
document.addEventListener("mouseup",async e=>{
  if(!gdrag)return;
  const g=gdrag;gdrag=null;
  if(!g.moved){if(Math.abs(e.clientX-g.x0)<4)openDlg(g.i);return}
  const s=span(g.i);let a=s.a,b=s.b;
  if(g.mode==="move"){a+=g.moved;b+=g.moved}
  else if(g.mode==="end")b=Math.max(a,b+g.moved);
  else a=Math.min(b,a+g.moved);
  try{await api("PUT",`/api/issues/${g.i.id}/schedule`,{startDate:diso(a),dueDate:diso(b)});
    const sc=$("gwrap")?[$("gwrap").scrollLeft,$("gwrap").scrollTop]:null;
    await reload();if(sc&&$("gwrap")){$("gwrap").scrollLeft=sc[0];$("gwrap").scrollTop=sc[1]}}
  catch(err){flash(err);render()}
});
$("main").addEventListener("click",e=>{const l=e.target.closest("[data-gopen]");if(l){const i=issues.find(x=>x.id==l.dataset.gopen);if(i)openDlg(i)}});

// ---- Account
$("who").onclick=()=>{
  ["pw_old","pw_new","pw_rep"].forEach(id=>$(id).value="");$("pw_err").textContent="";
  bootstrap.Modal.getOrCreateInstance($("pwdlg")).show();
};
$("pw_save").onclick=async()=>{
  if($("pw_new").value!==$("pw_rep").value){$("pw_err").textContent=t("pw.mismatch");return}
  try{
    await api("POST","/api/me/password",{oldPassword:$("pw_old").value,newPassword:$("pw_new").value});
    bootstrap.Modal.getOrCreateInstance($("pwdlg")).hide();note(t("msg.pwChanged"));
  }catch(e){$("pw_err").textContent=e.message}
};

// ---- Dashboard
let dash=null, burn=null, bsel=0, bpts=false;
async function loadBurn(){
  const started=sprints.filter(s=>s.state!=="planned");
  if(!started.some(s=>s.id===bsel)){
    const a=started.find(s=>s.state==="active");
    bsel=a?a.id:(started.length?started[started.length-1].id:0);
  }
  burn=bsel?await api("GET",`/api/sprints/${bsel}/burndown?points=${bpts?1:0}`):null;
}
const kpi=(label,val,sub)=>`<div class="col-sm-6 col-lg-3"><div class="card"><div class="card-body"><div class="subheader">${label}</div><div class="h1 mb-0">${val}</div><div class="text-secondary small">${sub||""}</div></div></div></div>`;
const labelOf=l=>l===""?t("common.unassigned"):(["todo","inprogress","done"].includes(l)?slabel(l):TYPE[l]?TYPE[l]+" "+tlabel(l):l);
const bar1=(list,cls)=>{const m=Math.max(1,...list.map(c=>c.n));
  return list.map(c=>`<div class="mb-2"><div class="d-flex"><div>${esc(labelOf(c.label))}</div><div class="ms-auto text-secondary">${c.n}</div></div>
   <div class="progress progress-sm"><div class="progress-bar ${(cls&&cls[c.label])||"bg-blue"}" style="width:${100*c.n/m}%"></div></div></div>`).join("")||`<div class="text-secondary">${t("common.noData")}</div>`};
const bar2=list=>{const m=Math.max(1,...list.map(c=>c.n));
  return list.map(c=>`<div class="mb-2"><div class="d-flex"><div>${esc(labelOf(c.label))}</div><div class="ms-auto text-secondary">${t("dash.doneOf",c.done,c.n)}</div></div>
   <div class="progress progress-sm"><div class="progress-bar bg-green" style="width:${100*c.done/m}%"></div><div class="progress-bar bg-blue-lt" style="width:${100*(c.n-c.done)/m}%"></div></div></div>`).join("")||`<div class="text-secondary">${t("common.noData")}</div>`};
function burnSvg(b){
  if(!b||!b.days.length)return `<div class="text-secondary">${t("dash.noBurn")}</div>`;
  const W=700,H=280,L=44,R=14,T=12,B=34,n=b.days.length;
  const maxV=Math.max(1,...b.days.map(d=>Math.max(d.remaining,d.total,Math.ceil(d.ideal))));
  const x=i=>L+(n>1?i*(W-L-R)/(n-1):(W-L-R)/2), y=v=>T+(H-T-B)*(1-v/maxV);
  const line=(f,keep)=>b.days.map((d,i)=>keep(d)?x(i).toFixed(1)+","+y(f(d)).toFixed(1):null).filter(Boolean).join(" ");
  const step=Math.max(1,Math.ceil(n/8));
  let g="";
  for(let k=0;k<=4;k++){const v=maxV*k/4;
    g+=`<line x1="${L}" x2="${W-R}" y1="${y(v)}" y2="${y(v)}" stroke="var(--tblr-border-color)"/><text x="${L-6}" y="${y(v)+4}" text-anchor="end" font-size="11" fill="var(--tblr-secondary)">${Math.round(v)}</text>`}
  b.days.forEach((d,i)=>{if(i%step===0||i===n-1)g+=`<text x="${x(i)}" y="${H-10}" text-anchor="middle" font-size="11" fill="var(--tblr-secondary)">${d.day.slice(5)}</text>`});
  const dots=b.days.map((d,i)=>d.remaining>=0?`<circle cx="${x(i)}" cy="${y(d.remaining)}" r="3.5" fill="var(--tblr-primary)"/>`:"").join("");
  return `<svg viewBox="0 0 ${W} ${H}" style="width:100%;height:auto">${g}
   <polyline fill="none" stroke="var(--tblr-orange)" stroke-width="1.5" stroke-dasharray="2 3" points="${line(d=>d.total,d=>d.remaining>=0)}"/>
   <polyline fill="none" stroke="var(--tblr-secondary)" stroke-width="1.5" stroke-dasharray="6 4" points="${line(d=>d.ideal,()=>true)}"/>
   <polyline fill="none" stroke="var(--tblr-primary)" stroke-width="2.5" points="${line(d=>d.remaining,d=>d.remaining>=0)}"/>${dots}</svg>`;
}
function dashHtml(){
  if(!pid||!dash)return noProject();
  const pct=dash.total?Math.round(100*dash.done/dash.total):0;
  const started=sprints.filter(s=>s.state!=="planned");
  const noPts=bpts&&burn&&burn.days.length&&burn.days.every(d=>d.total===0);
  const card=(title,body,cols)=>`<div class="${cols||"col-md-4"}"><div class="card h-100"><div class="card-header"><h3 class="card-title">${title}</h3></div><div class="card-body">${body}</div></div></div>`;
  const stCls={todo:"bg-secondary",inprogress:"bg-blue",done:"bg-green"}, prCls={high:"bg-red",medium:"bg-yellow",low:"bg-secondary"};
  const spRows=dash.sprints.map(s=>`<tr><td>${esc(s.name)}</td><td><span class="badge ${s.state==="active"?"bg-green":s.state==="closed"?"bg-secondary":"bg-blue-lt"} text-white">${stlabel(s.state)}</span></td><td>${s.doneIssues}/${s.issues}</td><td>${s.donePoints}/${s.points}</td></tr>`).join("");
  return `<div class="row row-cards mb-3">${kpi(t("dash.total"),dash.total,t("dash.open",dash.open))}${kpi(t("dash.done"),pct+" %",t("dash.xOfY",dash.done,dash.total))}
   ${kpi("Story Points",`${dash.donePoints} / ${dash.points}`,t("dash.doneTotal"))}${kpi(t("dash.attention"),dash.highOpen,t("dash.attentionSub",dash.unassigned))}</div>
  <div class="card mb-3"><div class="card-header"><h3 class="card-title">Burndown</h3><div class="ms-auto d-flex gap-3 align-items-center">
    <select id="d_sprint" class="form-select form-select-sm w-auto">${started.map(s=>`<option value="${s.id}" ${s.id===bsel?"selected":""}>${esc(s.name)} (${stlabel(s.state)})</option>`).join("")||"<option>–</option>"}</select>
    <label class="form-check m-0"><input type="checkbox" id="d_pts" class="form-check-input" ${bpts?"checked":""}><span class="form-check-label">${t("dash.byPoints")}</span></label></div></div>
   <div class="card-body">${noPts?`<div class="alert alert-warning">${t("dash.noPoints")}</div>`:""}${burnSvg(burn)}
    <div class="small text-secondary mt-2"><span style="color:var(--tblr-primary)">━</span> ${t("dash.remaining")} &nbsp; <span>╌</span> ${t("dash.ideal")} &nbsp; <span style="color:var(--tblr-orange)">┅</span> ${t("dash.scope")} &nbsp;·&nbsp; ${t("dash.eod")}</div></div></div>
  <div class="row row-cards mb-3">${card(t("dash.byStatus"),bar1(dash.byStatus,stCls))}${card(t("dash.byType"),bar1(dash.byType))}${card(t("dash.byPrio"),bar1(dash.byPriority,prCls))}</div>
  <div class="row row-cards">${card(t("dash.byAssignee"),bar2(dash.byAssignee),"col-md-6")}
   ${card(t("dash.velocity"),`<table class="table table-sm"><thead><tr><th>Sprint</th><th>Status</th><th>Issues</th><th>${t("issue.points")}</th></tr></thead><tbody>${spRows||`<tr><td colspan="4" class="text-secondary">${t("dash.noSprints")}</td></tr>`}</tbody></table>`,"col-md-6")}</div>`;
}

// ---- Right panel: overview of the current project
async function renderOverview(){
  if(!me||srTab!=="overview"||html.classList.contains("sr-collapsed"))return;
  const el=$("srOverview");
  if(!pid){el.innerHTML=`<div class="p-3">${noProject()}</div>`;return}
  const p=projects.find(x=>x.id===pid)||{};
  const sp=sprints.find(s=>s.state==="active");
  const spIss=sp?issues.filter(i=>i.sprintId===sp.id):[], spDone=spIss.filter(i=>i.status==="done").length;
  const mine=issues.filter(i=>i.assignee===me.name&&i.status!=="done");
  let fileBox="";
  if(can("file.view")){
    try{const u=await api("GET",`/api/projects/${pid}/files/usage`);
      const recent=(await api("GET",`/api/projects/${pid}/files`)).slice(0,5);
      fileBox=`<div class="px-3 pt-3"><div class="subheader mb-1">${t("view.files")}</div><div class="small text-secondary mb-1">${t("files.usage",u.count,fmtSize(u.bytes))}</div>
       ${recent.map(a=>`<div class="text-truncate small"><span class="file-ico">${fileIcon(a)}</span><a href="/api/files/${a.id}" download>${esc(a.name)}</a></div>`).join("")||`<div class="small text-secondary">${t("files.none")}</div>`}</div>`}catch(e){}
  }
  el.innerHTML=`<div class="px-3 pt-3"><div class="subheader mb-1">${t("nav.project")}</div><div class="fw-bold">${esc(p.key)} – ${esc(p.name)}</div>
    <div class="small text-secondary">${t("side.counts",issues.length,issues.filter(i=>i.status!=="done").length,epics.length)}</div></div>
   <div class="px-3 pt-3"><div class="subheader mb-1">${t("side.activeSprint")}</div>${sp?`<div>${esc(sp.name)}</div>
    <div class="progress progress-sm my-1"><div class="progress-bar bg-green" style="width:${spIss.length?100*spDone/spIss.length:0}%"></div></div>
    <div class="small text-secondary">${t("dash.xOfY",spDone,spIss.length)}</div>`:`<div class="small text-secondary">${t("side.noSprint")}</div>`}</div>
   <div class="px-3 pt-3"><div class="subheader mb-1">${t("side.mine",mine.length)}</div>
    <div class="list-group list-group-flush">${mine.slice(0,8).map(i=>`<a href="#" class="list-group-item list-group-item-action px-0 py-1 small" data-oissue="${i.id}"><span title="${esc(tlabel(i.type))}">${TYPE[i.type]||"🔵"}</span> <b>${esc(i.key)}</b> ${esc(i.title)}</a>`).join("")||`<div class="small text-secondary">${t("common.empty")}</div>`}</div></div>
   ${fileBox}
   <div class="px-3 py-3 small text-secondary">${t("side.shortcuts")}</div>`;
}
$("srOverview").onclick=e=>{const a=e.target.closest("[data-oissue]");if(!a)return;e.preventDefault();const i=issues.find(x=>x.id==a.dataset.oissue);if(i)openDlg(i)};

// ---- Print & reports
const ptable=list=>`<table><thead><tr><th>Key</th><th>${t("issue.title")}</th><th>${t("issue.type")}</th><th>Prio</th><th>Status</th><th>${t("issue.assignee")}</th><th>${t("issue.pointsShort")}</th><th>Epic</th></tr></thead><tbody>${
  list.map(i=>`<tr><td>${esc(i.key)}</td><td>${esc(i.title)}</td><td>${esc(tlabel(i.type))}</td><td>${i.priority}</td><td>${slabel(i.status)}</td><td>${esc(i.assignee)}</td><td>${i.points||""}</td><td>${esc((epicOf(i.epicId)||{}).name||"")}</td></tr>`).join("")
  ||`<tr><td colspan="8" class="muted">${t("rep.noIssues")}</td></tr>`}</tbody></table>`;
const stamp=()=>`${new Date().toLocaleString(LANG==="de"?"de-DE":"en-GB")} · ${esc(me.name)}`;
function doPrint(h){
  const pa=$("printArea");pa.innerHTML=h;document.body.classList.add("print-doc");
  const done=()=>{document.body.classList.remove("print-doc");pa.innerHTML="";window.removeEventListener("afterprint",done)};
  window.addEventListener("afterprint",done);
  setTimeout(()=>window.print(),50);
}
function reportHtml(kind,sprintId,onlyFiltered){
  const p=projects.find(x=>x.id===pid)||{key:"",name:""};
  const src=onlyFiltered?issues.filter(match):issues;
  const head=`<h1>${esc(p.key)} – ${esc(p.name)}</h1><div class="muted">${stamp()}</div>`;
  if(kind==="sprint"){
    const s=sprints.find(x=>x.id===sprintId);if(!s)throw new Error(t("rep.noSprint"));
    const list=src.filter(i=>i.sprintId===s.id),done=list.filter(i=>i.status==="done");
    const pts=list.reduce((a,i)=>a+i.points,0),dpts=done.reduce((a,i)=>a+i.points,0);
    const span=(s.startedAt||"").slice(0,10)?`${s.startedAt.slice(0,10)}${s.endedAt?" – "+s.endedAt.slice(0,10):" – "+t("rep.running")}`:t("rep.notStarted");
    return `${head}<h2>${t("rep.sprintReport")}: ${esc(s.name)} (${stlabel(s.state)})</h2><div class="muted">${span} · ${t("rep.sprintSum",done.length,list.length,dpts,pts)}</div>${ptable(list)}`;
  }
  if(kind==="epics"){
    const parts=epics.map(e=>{const list=src.filter(i=>i.epicId===e.id),d=list.filter(i=>i.status==="done").length;
      return `<h2>${esc(e.key)} ${esc(e.name)} <span class="muted">(${e.status==="done"?t("epic.done"):t("epic.open")}, ${t("rep.epicSum",d,list.length)})</span></h2>${e.description?`<div>${esc(e.description)}</div>`:""}${ptable(list)}`}).join("");
    return `${head}${parts}<h2>${t("filter.noEpic")}</h2>${ptable(src.filter(i=>!epicOf(i.epicId)))}`;
  }
  const secs=sprints.filter(s=>s.state!=="closed"||src.some(i=>i.sprintId===s.id))
    .map(s=>`<h2>${esc(s.name)} <span class="muted">(${stlabel(s.state)})</span></h2>${ptable(src.filter(i=>i.sprintId===s.id))}`).join("");
  return `${head}${secs}<h2>Backlog</h2>${ptable(src.filter(i=>!i.sprintId||!sprints.some(s=>s.id===i.sprintId)))}`;
}
function printCardHtml(){
  const def=(sprints.find(s=>s.state==="active")||sprints[sprints.length-1]||{}).id;
  return `<div class="col-12"><div class="card mb-3"><div class="card-header"><h3 class="card-title">${t("rep.title")}</h3></div><div class="card-body">
   <div class="row g-2 align-items-center">
    <div class="col-md-4"><select id="p_rep" class="form-select">${opts([["issues",t("rep.kindIssues")],["sprint",t("rep.sprintReport")],["epics",t("rep.kindEpics")]],"issues")}</select></div>
    <div class="col-md-3"><select id="p_sprint" class="form-select">${opts(sprints.map(s=>[s.id,esc(s.name)+" ("+stlabel(s.state)+")"]),def)}</select></div>
    <div class="col-auto"><label class="form-check m-0"><input type="checkbox" id="p_flt" class="form-check-input"><span class="form-check-label">${t("rep.onlyFiltered")}</span></label></div>
    <div class="col-auto"><button class="btn btn-primary" data-act="printrep">${t("common.print")}</button></div></div>
   <div class="small text-secondary mt-2">${t("rep.hint")}</div></div></div></div>`;
}
async function printIssue(i){
  const [cm,ls]=await Promise.all([api("GET",`/api/issues/${i.id}/comments`),api("GET",`/api/issues/${i.id}/links`)]);
  const sp=sprints.find(x=>x.id===i.sprintId),ep=epicOf(i.epicId),p=projects.find(x=>x.id===pid)||{name:""};
  const row=(k,v)=>`<tr><th style="width:22%">${k}</th><td>${v||""}</td></tr>`;
  const lk=ls.map(l=>{const out=l.fromId===i.id,o=issues.find(x=>x.id===(out?l.toId:l.fromId));
    return `<li>${LDIR(out,l.type)}: ${o?esc(o.key)+" "+esc(o.title):"("+t("common.deleted")+")"}</li>`}).join("");
  doPrint(`<h1>${esc(i.key)} – ${esc(i.title)}</h1><div class="muted">${esc(p.name)} · ${stamp()}</div>
   <table style="margin-top:10px">${row(t("issue.type"),esc(tlabel(i.type)))}${row(t("issue.priority"),i.priority)}${row("Status",slabel(i.status))}${row(t("issue.responsible"),esc(plabel(i.assignee)))}${row(t("issue.start"),esc(i.startDate))}${row(t("issue.due"),esc(i.dueDate))}${row("Sprint",sp?esc(sp.name):"Backlog")}${row("Epic",ep?esc(ep.name):"")}${row("Story Points",i.points||"")}</table>
   <h2>${t("issue.description")}</h2><pre>${esc(i.description)||"–"}</pre>
   <h2>${t("issue.links")}</h2>${lk?`<ul>${lk}</ul>`:`<div class="muted">${t("common.none")}</div>`}
   <h2>${t("issue.comments")}</h2>${cm.length?cm.map(c=>`<div style="margin-bottom:6px"><b>${esc(c.author)}</b> <span class="muted">${esc(c.created)}</span><pre>${esc(c.text)}</pre></div>`).join(""):`<div class="muted">${t("common.none")}</div>`}`);
}
$("printBtn").onclick=()=>window.print();
$("printIssue").onclick=()=>{if(cur&&cur.id)printIssue(cur).catch(e=>{$("err").textContent=e.message})};

// ---- Import / export
let xfer={text:"",name:""}, xres="";
function transferHtml(){
  if(!pid&&!can("data.admin"))return noProject();
  const p=projects.find(x=>x.id===pid), key=p?esc(p.key):"–";
  const imp=can("data.import")||can("data.admin");
  return `<div class="row"><div class="col-lg-6"><div class="card mb-3"><div class="card-header"><h3 class="card-title">Export</h3></div><div class="card-body">
   <div class="mb-2"><select id="x_fmt" class="form-select">${opts([["json",t("x.json")],["csv",t("x.csv")],["xlsx",t("x.xlsx")],["md",t("x.md")],["html",t("x.html")]],"json")}</select></div>
   <div class="mb-3"><select id="x_scope" class="form-select">${opts([["cur",t("x.current",key)],...(can("data.admin")?[["all",t("x.all")]]:[])],"cur")}</select></div>
   <button class="btn btn-primary" data-act="export">${t("x.export")}</button>
   <textarea id="x_out" class="form-control mt-3" rows="10" readonly>${esc(xfer.text)}</textarea>
   <div class="mt-2 d-flex gap-2"><button class="btn btn-sm" data-act="xdl">${t("x.download")}</button><button class="btn btn-sm" data-act="xcopy">${t("x.copy")}</button>
    ${can("data.admin")?`<button class="btn btn-sm" data-act="xsave">${t("x.save")}</button>`:""}</div>
   <div id="x_msg" class="small text-secondary mt-2"></div></div></div></div>
   ${imp?`<div class="col-lg-6"><div class="card mb-3"><div class="card-header"><h3 class="card-title">Import</h3></div><div class="card-body">
    <div class="mb-2"><select id="i_fmt" class="form-select">${opts([...(can("data.import")?[["csv",t("i.csv",key)]]:[]),...(can("data.admin")&&can("project.manage")?[["json",t("i.json")]]:[])],"csv")}</select></div>
    <input type="file" id="i_file" class="form-control mb-2" accept=".json,.csv,.txt">
    <textarea id="i_text" class="form-control" rows="8" placeholder="${t("i.pastePh")}"></textarea>
    <div class="form-check mt-2"><input class="form-check-input" type="checkbox" id="i_dry"><label class="form-check-label" for="i_dry">${t("i.dry")}</label></div>
    <button class="btn btn-primary mt-2" data-act="import">${t("i.import")}</button>
    <div class="small text-secondary mt-2">${t("i.hint")}</div>
    <div id="i_res">${xres}</div></div></div></div>`:""}${printCardHtml()}</div>`;
}
async function doExport(){
  const fmt=$("x_fmt").value,all=$("x_scope").value==="all",p=projects.find(x=>x.id===pid);
  if(!all&&!p)throw new Error(t("common.noProject"));
  if(fmt==="json"){
    const d=await api("GET","/api/export/json?project="+(all?0:pid));
    xfer={text:JSON.stringify(d,null,2),name:all?"neko-projects-all.json":`${p.key}.json`,kind:"json"};
  }else{
    if(all)throw new Error(t("x.singleOnly"));
    if(fmt==="xlsx"){
      const blob=await (await apiRaw("/api/export/xlsx?project="+pid)).blob();
      xfer={text:"",blob,name:`${p.key}-issues.xlsx`,kind:"xlsx"};
      $("x_out").value=t("x.binary",xfer.name,blob.size);
      $("x_msg").textContent=xfer.name;
      return;
    }
    xfer={text:await apiText(`/api/export/${fmt}?project=${pid}`),name:`${p.key}-${fmt==="csv"?"issues":t("x.reportFile")}.${fmt}`,kind:fmt};
  }
  $("x_out").value=xfer.text;
  $("x_msg").textContent=t("x.chars",xfer.name,xfer.text.length);
}
function xDownload(){
  if(!xfer.text&&!xfer.blob)return;
  const bom=/\.csv$/i.test(xfer.name)?"\uFEFF":"";
  const blob=xfer.blob||new Blob([bom+xfer.text],{type:"text/plain;charset=utf-8"});
  const a=document.createElement("a");
  a.href=URL.createObjectURL(blob);
  a.download=xfer.name;document.body.appendChild(a);a.click();a.remove();
  $("x_msg").textContent=t("x.dlStarted");
}
async function xCopy(){
  if(xfer.blob){$("x_msg").textContent=t("x.noCopyBinary");return}
  if(!xfer.text)return;
  try{await navigator.clipboard.writeText(xfer.text)}catch(e){const x=$("x_out");x.select();document.execCommand("copy")}
  $("x_msg").textContent=t("x.copied");
}
async function xSave(){
  if(xfer.kind==="xlsx"){
    const r=await api("POST","/api/export/save-xlsx",{project:pid});
    $("x_msg").textContent=t("x.saved",r.path);return;
  }
  if(!xfer.text)return;
  const r=await api("POST","/api/export/save",{name:xfer.name,content:xfer.text});
  $("x_msg").textContent=t("x.saved",r.path);
}
async function doImport(){
  const fmt=$("i_fmt").value,text=$("i_text").value.trim(),dry=$("i_dry").checked,q=dry?"?dry=1":"";
  if(!text)throw new Error(t("i.empty"));
  if(fmt==="csv"){
    const r=await api("POST",`/api/projects/${pid}/import/csv${q}`,{csv:text});
    xres=`<div class="alert alert-${dry?"info":"success"} mt-3">${dry?t("i.previewCsv",r.imported):t("i.doneCsv",r.imported)}${r.preview&&r.preview.length?`<br><span class="small">${t("i.examples")}: ${r.preview.map(esc).join(" · ")}</span>`:""}</div>`
      +(r.errors.length?`<div class="alert alert-warning">${r.errors.map(esc).join("<br>")}</div>`:"");
  }else{
    let d;try{d=JSON.parse(text)}catch(e){throw new Error(t("i.badJson"))}
    const r=await api("POST","/api/import/json"+q,d);
    xres=`<div class="alert alert-${dry?"info":"success"} mt-3">${t(dry?"i.previewJson":"i.doneJson",r.projects,r.boards,r.sprints,r.epics,r.issues,r.links,r.comments)}</div>`;
  }
  if(dry){$("i_res").innerHTML=xres;return}
  await boot();
}
$("main").onchange=e=>{
  if(e.target.id==="d_sprint"||e.target.id==="d_pts"){bsel=+$("d_sprint").value;bpts=$("d_pts").checked;loadBurn().then(render).catch(flash);return}
  if(e.target.id!=="i_file"||!e.target.files[0])return;
  const f=e.target.files[0],rdr=new FileReader();
  rdr.onload=()=>{let x=String(rdr.result);if(x.charCodeAt(0)===0xFEFF)x=x.slice(1);
    $("i_text").value=x;if(/\.json$/i.test(f.name)&&[...$("i_fmt").options].some(o=>o.value==="json"))$("i_fmt").value="json"};
  rdr.readAsText(f);
};

async function openIssue(id,projId){
  if(projId&&projId!==pid){pid=projId;localStorage.setItem("pid",pid);fillSelects()}
  await reload();
  const i=issues.find(x=>x.id===id);
  if(i)openDlg(i);
}

// ---- Notifications (right panel)
async function loadNotes(){
  try{
    const n=await api("GET","/api/notifications"), un=n.filter(x=>!x.read).length;
    [$("badge"),$("badge2")].forEach(b=>{b.textContent=un;b.style.display=un?"":"none"});
    $("nlist").innerHTML=n.map(x=>`<a href="#" class="list-group-item list-group-item-action ${x.read?"":"fw-bold"}" data-n="${x.id}" data-i="${x.issueId}" data-p="${x.projectId}">${esc(x.text)}<div class="text-secondary small fw-normal">${esc(x.created)}</div></a>`).join("")
      ||`<div class="p-3 text-secondary">${t("side.noNotes")}</div>`;
  }catch(e){}
}
$("nlist").onclick=async e=>{
  const a=e.target.closest("[data-n]");if(!a)return;e.preventDefault();
  try{await api("POST",`/api/notifications/${a.dataset.n}/read`);await openIssue(+a.dataset.i,+a.dataset.p);loadNotes()}catch(err){flash(err)}
};
$("readall").onclick=async e=>{
  e.preventDefault();e.stopPropagation();
  try{await api("POST","/api/notifications/0/read");loadNotes()}catch(err){flash(err)}
};

// ---- Issue dialog
async function openDlg(i){
  i=i||{id:0,title:"",description:"",type:"task",priority:"medium",assignee:"",status:"todo",sprintId:0};
  cur=i;
  const editable=i.id?can("issue.edit"):can("issue.create");
  $("dlgTitle").textContent=i.id?i.key:t("issue.new");
  $("f_id").value=i.id;$("f_title").value=i.title;$("f_desc").value=i.description||"";
  $("f_type").value=i.type;$("f_prio").value=i.priority;const asg=i.assignee||"";
  // Every issue has exactly one responsible user; new issues default to the current user
  const who=i.id?asg:(asg||me.name);
  const names=[...new Set([...people.map(p=>p.name),...(who?[who]:[])])];
  $("f_ass").innerHTML=(who?"":`<option value="">${t("issue.chooseResponsible")}</option>`)
    +names.map(n=>`<option value="${esc(n)}">${esc(plabel(n))}${person(n)?"":" – "+t("user.inactive")}</option>`).join("");
  $("f_ass").value=who;
  $("f_start").value=i.startDate||"";$("f_due").value=i.dueDate||"";
  $("f_sprint").innerHTML=`<option value="0">Backlog</option>`+sprints.filter(s=>s.state!=="closed"||s.id===i.sprintId).map(s=>`<option value="${s.id}">${esc(s.name)}</option>`).join("");
  $("f_sprint").value=i.sprintId||0;$("f_pts").value=i.points||0;
  $("f_epic").innerHTML=`<option value="0">${t("issue.noEpic")}</option>`+epics.filter(e=>e.status==="open"||e.id===i.epicId).map(e=>`<option value="${e.id}">${esc(e.name)}</option>`).join("");
  $("f_epic").value=i.epicId||0;
  ["f_title","f_desc","f_type","f_prio","f_ass","f_sprint","f_pts","f_epic","f_start","f_due"].forEach(id=>$(id).disabled=!editable);
  $("save").style.display=editable?"":"none";
  $("del").style.display=i.id&&can("issue.delete")?"":"none";$("printIssue").style.display=i.id?"":"none";$("cbox").style.display=i.id?"":"none";$("err").textContent="";
  $("clist").innerHTML="";$("a_file").value="";
  modal().show();
  renderLinks();
  renderAttachments();
  if(i.id)loadComments();
}
async function loadComments(){
  try{const c=await api("GET",`/api/issues/${cur.id}/comments`);
  $("clist").innerHTML=c.map(x=>`<div class="mb-2"><b>${esc(x.author)}</b> <span class="text-secondary small">${esc(x.created)}</span><div>${esc(x.text)}</div></div>`).join("")||`<div class="text-secondary">${t("issue.noComments")}</div>`}catch(e){}
}
$("c_add").onclick=async()=>{
  try{await api("POST",`/api/issues/${cur.id}/comments`,{text:$("c_text").value});$("c_text").value="";loadComments()}catch(e){$("err").textContent=e.message}
};
$("save").onclick=async()=>{
  const id=+$("f_id").value;
  const body={title:$("f_title").value,description:$("f_desc").value,type:$("f_type").value,priority:$("f_prio").value,
    assignee:$("f_ass").value,sprintId:+$("f_sprint").value,points:+$("f_pts").value||0,epicId:+$("f_epic").value||0,status:cur.status,
    startDate:$("f_start").value,dueDate:$("f_due").value};
  if(!body.assignee){$("err").textContent=t("issue.responsibleRequired");return}
  try{
    const saved=id?await api("PUT","/api/issues/"+id,body):await api("POST",`/api/projects/${pid}/issues`,body);
    if(!id&&$("a_file").files.length)await uploadFiles($("a_file").files,saved.id,null);
    modal().hide();reload();
  }catch(e){$("err").textContent=e.message}
};
$("del").onclick=async()=>{
  if(!$("del").dataset.sure){$("del").dataset.sure="1";$("del").textContent=t("common.reallyDelete");return}
  delete $("del").dataset.sure;$("del").textContent=t("common.delete");
  try{await api("DELETE","/api/issues/"+$("f_id").value);modal().hide();reload()}catch(e){$("err").textContent=e.message}
};
$("dlg").addEventListener("hidden.bs.modal",()=>{delete $("del").dataset.sure;$("del").textContent=t("common.delete")});

setLang(LANG);
boot();
