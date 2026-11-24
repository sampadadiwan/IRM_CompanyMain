# Showcase scenario (crm-connectors-hubspot-dynamics H18): LP pays → the LP's CapHive commitment row in the
# simulated Dynamics 365 shows paid to date.
class ShowcaseLpPaysToDynamics < ShowcaseCrmLpPays
  scenario key: "lp_pays_to_dynamics", title: "LP pays → Dynamics 365 updated", milestone: "M2",
           description: "Record a payment; the LP's Dynamics 365 commitment row shows paid to date.", vendor: "Dynamics 365"
  crm "dynamics", "Dynamics 365"
end
