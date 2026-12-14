import { Controller } from "@hotwired/stimulus"
import { setupAccessiblePagination } from "controllers/datatable_accessibility"
import { emptyStateDataTableLanguage } from "custom/empty_state"

export default class extends Controller {
  connect() {

      // Setup - add a text input to each footer cell
      $('#notes-datatable tfoot th').each( function () {
          var title = $(this).text();
          $(this).html( '<input type="text" placeholder="Search '+title+'" />' );
      } );


      let table = $('#notes-datatable').dataTable({
        "processing": true,
        "serverSide": true,
        "ajax": {
          "url": $('#notes-datatable').data('source')
        },
        "pagingType": "full_numbers",
        // The shared empty-state block for an empty table or a search with no match (custom/empty_state.js)
        language: { ...emptyStateDataTableLanguage },
        "columns": [
          {"data": "id"},
          {"data": "user_full_name"},
          {"data": "entity_name"},
          {"data": "investor_name"},
          {"data": "details"},
          {"data": "created_at"}
        ],
        // pagingType is optional, if you want full pagination controls.
        // Check dataTables documentation to learn more about
        // available options.


        initComplete: function () {
          // Apply the search
          this.api().columns().every( function () {
              var that = this;

              $( 'input', this.footer() ).on( 'keyup change clear', function () {
                  if ( that.search() !== this.value ) {
                      that
                          .search( this.value )
                          .draw();
                  }
              } );
          } );
        }
      });
      // Call for setting up accessible pagination that says aria label as pagination
      setupAccessiblePagination($('#notes-datatable').DataTable());
      $('#notes-datatable').on('draw.dt', () => setupAccessiblePagination($('#notes-datatable').DataTable()));

      // Ensure DataTable is destroyed, else it gets duplicated
      $(document).on('turbo:before-cache', function() {
        table.destroy();
      });






  }

}
