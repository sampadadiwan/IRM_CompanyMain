import Highcharts from "highcharts"
import "highcharts-more"
import "highcharts/modules/exporting"
import "highcharts/modules/offline-exporting"
import "highcharts/modules/sankey"
import "highcharts/modules/heatmap"
import "highcharts/modules/funnel"
import "highcharts/modules/accessibility"
import { Chart, registerables } from "chart.js"
import ChartDataLabels from "chartjs-plugin-datalabels"

// Make Highcharts globally available for Chartkick and other scripts
window.Highcharts = Highcharts

// Chart.js is served only via the importmap (single copy). Register all built-in
// components and expose the constructor globally for inline view scripts that call
// `new Chart(...)` on DOMContentLoaded/turbo:load (modules execute before both events).
Chart.register(...registerables)
window.Chart = Chart
// Inline view scripts opt in per page via Chart.register(ChartDataLabels); they only
// need the plugin reachable as a global (previously provided by a CDN UMD script).
window.ChartDataLabels = ChartDataLabels

// Global Highcharts configuration
Highcharts.setOptions({
  lang: {
    thousandsSep: ',',
    decimalPoint: '.'
  }
});

/**
 * Global handler for chart clicks to enable interactive filtering.
 * Updates the URL with Ransack parameters and refreshes the target Turbo Frame.
 * 
 * @param {string} param - The Ransack query parameter (e.g., 'q[category_eq]')
 * @param {string} value - The value from the clicked chart point
 * @param {string} frameId - The ID of the Turbo Frame to refresh
 */
window.handleChartClick = function(param, value, frameId) {
  // Ignore clicks on aggregated "Others" slices
  if (value === "Others") return;

  const frame = document.getElementById(frameId);

  // Filter the list the frame shows, not the page around it. A frame embedded in another page
  // (e.g. the KYC table on /investors/169, src=/investor_kycs?investor_id=169) has its own URL;
  // building on window.location would load the whole investor page into the frame and drop investor_id.
  // A frame rendered inline by its own index page has no src (or, after one click, a src on the page's own
  // path), so the page URL is the list URL there — compare paths, not just "has a src".
  const frameUrl = frame && frame.src ? new URL(frame.src, window.location.href) : null;
  const embedded = !!frameUrl && frameUrl.pathname !== window.location.pathname;
  const url = embedded ? frameUrl : new URL(window.location.href);

  // Map human-readable chart labels to database-friendly boolean strings
  let filterValue = value;
  if (value === "Verified" || value === "Completed") filterValue = "true";
  if (value === "Unverified" || value === "Pending") filterValue = "false";

  // Append or update the Ransack filter in the URL
  url.searchParams.set(param, filterValue);

  // Update the target Turbo Frame to reflect the new filters
  if (frame) {
    frame.src = url.toString();
    // Update browser history so filters persist on page refresh — only when the frame's URL is the page's own;
    // pushing an embedded frame's URL would turn the address bar into the list page (refresh leaves the investor)
    if (!embedded) window.history.pushState({}, "", url.toString());
  } else {
    // Fallback to full page visit if frame is not found
    window.Turbo.visit(url.toString());
  }
};

/**
 * Global Highcharts event listener.
 * Intercepts point clicks and triggers handleChartClick if the series is marked as 'clickable'.
 * Also dispatches a 'chart:grid-filter' CustomEvent when plotOptions.series.gridFilterType is set,
 * so the AG Grid controller can filter without any per-chart timing/binding logic.
 */
Highcharts.addEvent(Highcharts.Point, 'click', function () {
  const seriesOptions = this.series.options;
  const plotSeries = this.series.chart.options.plotOptions?.series;
  const value = (this.series.type === 'pie') ? this.name : (this.category || this.name);

  // AG Grid filtering — driven by gridFilterType on plotOptions.series (set in the Ruby helper)
  const filterType = plotSeries?.gridFilterType;
  if (filterType) {
    document.dispatchEvent(new CustomEvent('chart:grid-filter', {
      detail: { type: filterType, value: value }
    }));
  }

  // KYC donut filtering — maps segment label to status and dispatches to Stimulus controller
  const kycDonutType = plotSeries?.kycDonutType;
  if (kycDonutType) {
    const segmentMap = plotSeries.kycSegmentMap || {};
    const status = segmentMap[value];
    if (status) {
      document.dispatchEvent(new CustomEvent('kyc:donut-filter', {
        detail: { kycType: kycDonutType, status: status }
      }));
    }
  }

  // Turbo Frame filtering (used by other pages)
  if (seriesOptions.clickable) {
    window.handleChartClick(seriesOptions.clickParam, value, seriesOptions.clickFrameId);
  }
});
