document.addEventListener("DOMContentLoaded",()=>{
 document.querySelectorAll('[data-bs-toggle="tooltip"]').forEach(e=>new bootstrap.Tooltip(e));
 // Pills that swap panes in place
 document.querySelectorAll("[data-show]").forEach(b=>b.addEventListener("click",e=>{e.preventDefault();show(b.dataset.show)}));
 const show=k=>{const [g,v]=k.split(":");document.querySelectorAll(`[data-pane^="${g}:"]`).forEach(p=>p.classList.toggle("on",p.dataset.pane===k));
  document.querySelectorAll(`[data-show^="${g}:"]`).forEach(p=>p.classList.toggle("active",p.dataset.show===k))};
 if(location.hash.includes("="))show(location.hash.slice(1).replace("=",":"));
 // Filter pills on a list
 document.querySelectorAll("[data-filter]").forEach(b=>b.addEventListener("click",e=>{e.preventDefault();const v=b.dataset.filter;
  document.querySelectorAll("[data-filter]").forEach(x=>x.classList.toggle("active",x===b));
  document.querySelectorAll("[data-kind]").forEach(r=>r.classList.toggle("d-none",v!=="all"&&r.dataset.kind!==v))}));
 // Add a charge: the suggestion shows for penal interest only; saving adds a row to Payments
 const q=i=>document.getElementById(i);
 if(q("charge")){const ok=()=>{q("csave").disabled=!(+q("camt").value>0&&q("creason").value.trim())};
  q("ctype").addEventListener("change",()=>{const p=q("ctype").value==="Penal interest";q("cwork").classList.toggle("d-none",!p);q("camt").value=p?"5917.81":"";q("creason").value="";ok()});
  ["camt","creason"].forEach(i=>q(i).addEventListener("input",ok));
  q("csave").addEventListener("click",()=>{bootstrap.Modal.getInstance(q("charge")).hide();show("l:pay");const a="₹"+(+q("camt").value).toLocaleString("en-IN",{minimumFractionDigits:2});
   const r=document.querySelector('[data-pane="l:pay"] tbody').insertRow(3);r.innerHTML='<td>15/04/2027 <span class="badge bg-secondary-subtle text-secondary"><i class="ti ti-receipt"></i> Charge</span><div class="text-muted small ps-3 mt-1"></div></td><td></td><td class="num"></td><td class="num">–</td><td class="num">–</td><td><a class="btn btn-sm btn-outline-secondary">Cancel charge</a></td>';
   r.cells[0].querySelector("div").textContent=q("creason").value;r.cells[1].textContent=q("ctype").value;r.cells[2].textContent=a;
   q("saved").classList.remove("d-none");q("saved-text").textContent="Charge of "+a+" added, due 15/04/2027."})}
 // Record receipt: the result is shown before saving
 const m=document.getElementById("receipt");if(!m)return;const $=i=>document.getElementById(i),f=n=>"₹"+n.toFixed(2)+" lakh";
 const calc=()=>{const c=+$("cash").value||0,t=+$("tax").value||0,s=c+t,due=24,o=$("result"),b=$("save");b.disabled=s<=0;
  $("total").textContent=f(s);
  o.textContent=s<=0?"Enter an amount above zero":s<due-.001?f(due-s)+" will stay overdue from 14/02/2027":s>due+.001?f(s-due)+" is more than is due. Keep it on account, or treat it as early repayment":"The payment due 14/02/2027 will be settled in full, 45 days late";
  $("excess").classList.toggle("d-none",!(s>due+.001))};
 ["cash","tax"].forEach(i=>$(i).addEventListener("input",calc));calc();
 $("save").addEventListener("click",()=>{const s=Math.min(24,(+$("cash").value||0)+(+$("tax").value||0));bootstrap.Modal.getInstance(m).hide();
  const row=$("kaveri-overdue");if(row){if(s>=24){row.remove()}else row.querySelector(".what-main").textContent="45 days overdue · "+f(24-s)}
  if($("c-overdue")){$("c-overdue").textContent=f(78-s).replace("lakh","L");$("c-received").textContent=Math.round((35+s)/77*100)+"%";
   const r=$("bar-feb");r.style.height=(s/40*130)+"px";
   const n=document.querySelectorAll(".attn-row").length;$("n-attn").textContent=n;
   if(s>=24){document.querySelectorAll(".n-overdue").forEach(x=>x.textContent=1);$("b0").textContent="₹16.00 cr · 2 loans";$("b0b").style.width="80%";$("b2").textContent="None";$("b2b").style.width="0"}}
  $("saved").classList.remove("d-none");$("saved-text").textContent="Receipt of "+f((+$("cash").value||0)+(+$("tax").value||0))+" recorded for Kaveri Logistics."+(row?"":" In the app, this page updates too; try it on Overview.")});
});