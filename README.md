# SlimC - compilador 

Compilador (análisis **léxico**, **sintáctico** y **semántico**) hecho con **Flex** y **Bison**.

## Archivos

| Archivo | Qué contiene |
|---|---|
| `lexer.l` | Fase 1, **léxica**: convierte el texto en tokens |
| `parser.y` | Fase 2, **sintáctica** (gramática), fase 3, **semántica**, y la **tabla de símbolos** |
| `correcto.c` | Programa válido; debe dar `ACCEPT` |
| `errores.c` | Programa con errores léxicos, sintácticos y semánticos |

## Cómo funciona

```
 programa.c  →  [LÉXICO]  →  tokens  →  [SINTÁCTICO]  →  estructura válida  →  [SEMÁNTICO]  →  ¿tiene sentido?
  (texto)       lexer.l                  parser.y                            parser.y + tabla
```

1. **Léxico (`lexer.l`):** agrupa caracteres en tokens. Por ejemplo, `int total = 5;` se convierte en `INT ID '=' ENTERO ';'`. Si encuentra un carácter que no reconoce, como `@`, reporta un **error léxico**.
2. **Sintáctico (`parser.y`):** revisa que los tokens sigan un orden válido según la gramática. `x = x + ;` es un **error sintáctico**. Con `error ';' { yyerrok; }` se salta hasta el siguiente `;` y sigue analizando, así reporta varios errores en una sola ejecución.
3. **Semántico (`parser.y`):** cada regla de la gramática ejecuta código C que consulta la **tabla de símbolos** para revisar:
   - variables no declaradas o fuera de ámbito,
   - que no se modifiquen constantes (`const`) ni macros (`#define`),
   - que el tipo del `return` coincida con el de la función,
   - variables en las condiciones de `if` y `while`.

  Por ejemplo: se permite pasar de `int` a `double`, pero **no** de `double` a `int`.


## Testing

### Paso 1: Comprobar que tienes las herramientas

```bash
flex --version
bison --version
gcc --version
```

Si falta alguna: `sudo apt install flex bison gcc`

### Paso 2: Compilacion
```bash
bison -d parser.y
flex lexer.l
gcc -o slimc parser.tab.c lex.yy.c
```

| Comando | Qué hace | Genera |
|---|---|---|
| `bison -d parser.y` | Convierte la gramática en código C del **parser**. `-d` además genera el `.h` con la lista de tokens | `parser.tab.c` y `parser.tab.h` |
| `flex lexer.l` | Convierte las expresiones regulares en código C del **lexer** | `lex.yy.c` |
| `gcc -o slimc ...` | Compila los dos `.c` y los une en un programa ejecutable | `slimc` |


### Paso 3: Probar el programa correcto

```bash
./slimc correcto.c
```

Salida esperada:

```
NOMBRE               CLASE      TIPO    AMBITO       ARIDAD  CONSTANTE
----------------------------------------------------------------------
LIMITE               macro      int     global       -       si
BASE                 constante  int     global       -       si
calcular             funcion    int     global       2       no
...
Errores léxicos:     0
Errores sintácticos: 0
Errores semánticos:  0
Resultado: ACCEPT
```

✅ No debe haber mensajes de error arriba de la tabla, y el resultado debe ser `ACCEPT`.

### Paso 4: Probar el programa con errores

```bash
./slimc errores.c
```

Salida esperada:

```
Error semántico en línea 3: macro 'LIMITE' ya definida.
Error semántico en línea 22: no se puede asignar un valor a la constante 'BASE'.
Error semántico en línea 23: la función 'calcular' espera 2 argumento(s), pero recibió 1.
Error semántico en línea 24: variable 'a' no declarada en el ámbito actual.
Error semántico en línea 25: tipo incompatible en argumento 1 de 'calcular' (se esperaba 'int', se recibió 'double').
Error semántico en línea 27: variable 'noDeclarada' no declarada en condición 'if'.
Error semántico en línea 31: variable 'contador' no declarada en condición 'while'.
Error léxico en línea 37: carácter no reconocido '@'.
Error sintáctico en línea 38: token inesperado ';'.
Error sintáctico en línea 39: token inesperado ';'.
...
Errores léxicos:     1
Errores sintácticos: 2
Errores semánticos:  7
Resultado: REJECT
```

Las primeras 7 líneas deben coincidir exactamente con los "Errores semánticos esperados" del PDF. Para revisar los números de línea, ve el archivo numerado:

```bash
cat -n errores.c
```

### Paso 5: Limpiar 

```bash
rm -f slimc parser.tab.c parser.tab.h lex.yy.c
```
