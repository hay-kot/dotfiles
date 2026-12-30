; extends

(field_declaration
  name: (field_identifier) @property)

(keyed_element
  .
  (literal_element
    [
      (identifier)
      (interpreted_string_literal)
      (raw_string_literal)
    ] @property))

((selector_expression
  field: (field_identifier) @variable.member) @_selector
  (#not-has-parent? @_selector call_expression))
