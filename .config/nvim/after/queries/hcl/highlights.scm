; extends

(attribute
  (identifier) @property)

(object_elem
  key: (expression
    (variable_expr
      (identifier) @property)))

(object_elem
  key: (expression
    (literal_value
      (string_lit
        (template_literal) @property))))
