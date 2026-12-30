; extends

((field_expression
  field: (field_identifier) @variable.member) @_access
  (#not-has-parent? @_access call_expression))
