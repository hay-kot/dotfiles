; extends

(pair
  key: (string) @property)

(keyword_argument
  name: (identifier) @property)

(class_definition
  body: (block
    (expression_statement
      (assignment
        left: (identifier) @property))))
