# Showcase scenario (crm-connectors-hubspot-dynamics H16): LP pays → the LP's CapHive commitment record in the
# simulated HubSpot shows paid to date.
class ShowcaseLpPaysToHubspot < ShowcaseCrmLpPays
  scenario key: "lp_pays_to_hubspot", title: "LP pays → HubSpot updated", milestone: "M2",
           description: "Record a payment; the LP's HubSpot commitment record shows paid to date.", vendor: "HubSpot"
  crm "hubspot", "HubSpot"
end
