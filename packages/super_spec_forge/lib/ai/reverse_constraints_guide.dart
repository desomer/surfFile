/// Consignes communes aux prompts Reverse Spec et Reverse Design Backend sur
/// les contraintes d'attributs (`schemaConstraints`) et leur origine dans le
/// code ([reverseSchemaConstraintsGuide]).
library;

/// Mots-clés acceptés dans `schemaConstraints`, sources à inspecter dans le
/// code et règles de preuve.
const String reverseSchemaConstraintsGuide = r'''
**Contraintes structurées (`schemaConstraints`)** — renseigne tout mot-clé JSON
Schema Draft 7 / 2020-12 que le code prouve, et omets les autres :

| Mots-clés | Où les chercher (exemples NestJS / class-validator, Zod, Bean Validation, ORM) |
|---|---|
| `minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum`, `multipleOf` | `@Min`, `@Max`, `@IsPositive`, `@IsDivisibleBy`, `@DecimalMin`, `.gt()`, `.multipleOf()`, comparaison avec une constante |
| `minLength`, `maxLength`, `pattern`, `format` | `@Length`, `@MinLength`, `@MaxLength`, `@Matches`, `@IsEmail`, `@IsUUID`, `@IsUrl`, `@Pattern`, `.regex()`, longueur de colonne |
| `contentMediaType`, `contentEncoding` | fichiers et contenus encodés : `@IsBase64`, type MIME contrôlé |
| `minItems`, `maxItems`, `uniqueItems`, `contains`, `minContains`, `maxContains`, `prefixItems` | `@ArrayMinSize`, `@ArrayMaxSize`, `@ArrayUnique`, `@ArrayContains`, tuple typé |
| `minProperties`, `maxProperties`, `additionalProperties`, `patternProperties`, `propertyNames` | `@IsNotEmptyObject`, `forbidNonWhitelisted`, `.strict()`, `Record<…>` et dictionnaires typés |
| `dependentRequired`, `dependentSchemas`, `if` / `then` / `else` | `@ValidateIf`, `superRefine`, champ exigé selon un autre |
| `oneOf`, `anyOf`, `allOf`, `not` | unions, discriminateurs, `@ApiExtraModels`, `@IsNotIn` |
| `const`, `examples`, `readOnly`, `writeOnly`, `deprecated` | littéral unique, `@ApiProperty({ example, readOnly, deprecated })`, champ généré par le serveur, mot de passe, `@deprecated` |
| `x-enumNames`, `x-enumDescriptions` | clés et commentaires des enums, tables de libellés, dans le même ordre que `enumValues` |
| `x-dateFormat` | format d'affichage ou d'échange explicite (`DD/MM/YYYY`) |
| `x-database-index` (`true`) | `@Index`, `index: true`, `unique: true`, migration |
| `x-searchable` (`true`) | champ réellement utilisé par un filtre, une recherche ou un tri |
| `x-mask` | voir ci-dessous |

- **Masque de saisie (`x-mask`)** : pour une chaîne à structure fixe (code,
  référence, code postal, téléphone, plaque, matricule, IBAN…), syntaxe
  `PatternMask` : `#` = chiffre, `A` = lettre, `U` = majuscule, `L` = minuscule,
  `*` = alphanumérique, `\` = échappement (ex. `"#####"`, `"## ## ## ## ##"`,
  `"UU-###-UU"`, `"CMD-####-####"`). Dans le JSON, `\` s'écrit `\\`.
- **Preuve exigée** : chaque contrainte vient d'un validateur, d'un schéma, d'une
  colonne ou d'une règle du code. Seul un masque peut être déduit d'un `pattern`
  de longueur fixe ou d'exemples concordants ; écris alors `Masque déduit du
  pattern` ou `Masque déduit des exemples` dans `constraints`. Ne déduis
  **jamais** une contrainte ou un masque du seul nom du champ.
- **Divergence** : si deux classes imposent des limites différentes au même champ,
  garde pour chacune la sienne et ouvre une question.
- Une contrainte non exprimable en JSON Schema va dans `constraints`, en texte.
- **Contrôle final** : pour chaque champ portant un validateur dans le code,
  vérifie que la contrainte correspondante figure dans `schemaConstraints`.
''';
