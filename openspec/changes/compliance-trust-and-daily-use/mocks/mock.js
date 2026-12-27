document.addEventListener("DOMContentLoaded",()=>{
 const all=(s,f)=>document.querySelectorAll(s).forEach(f),id=i=>document.getElementById(i);
 all('[data-bs-toggle="tooltip"]',e=>new bootstrap.Tooltip(e));
 // Pills that swap panes in place
 const show=k=>{const g=k.split(":")[0];all(`[data-pane^="${g}:"]`,p=>p.classList.toggle("on",p.dataset.pane===k));all(`[data-show^="${g}:"]`,p=>p.classList.toggle("active",p.dataset.show===k))};
 all("[data-show]",b=>b.addEventListener("click",e=>{e.preventDefault();show(b.dataset.show)}));
 if(location.hash.includes("="))show(location.hash.slice(1).replace("=",":"));
 const flash=t=>{const f=id("flash");f.classList.remove("d-none");f.querySelector("span").textContent=t;scrollTo(0,0)};
 // Any popup button that only confirms: close it and say what happened
 all("[data-done]",b=>b.addEventListener("click",()=>{bootstrap.Modal.getInstance(b.closest(".modal")).hide();flash(b.dataset.done);
  if(b.dataset.removes){const r=id(b.dataset.removes);if(r)r.remove();all(".n-wait",n=>n.textContent=document.querySelectorAll("[data-request]").length);
   if(!document.querySelector("[data-request]"))id("none-waiting").classList.remove("d-none")}}));
 // Reject needs a reason: the button stays off until there is one
 all("[data-needs]",b=>{const i=id(b.dataset.needs),f=()=>{b.disabled=!i.value.trim()};i.addEventListener("input",f);f()});
 // Explanation form: reason of 10 characters, review date after today and within 12 months
 if(id("ex-date")){const f=()=>{const d=id("ex-date").value,m=!d||d<="2026-12-27"?"Choose a review date after today":d>"2027-12-27"?"Choose a date within 12 months":"";
  id("ex-error").textContent=m;id("ex-send").disabled=!!m||id("ex-reason").value.trim().length<10};["ex-date","ex-reason"].forEach(i=>id(i).addEventListener("input",f));f()}
});
