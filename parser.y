/* SlimC - Analizador SINTACTICO y SEMANTICO (Bison), fases 2 y 3.
   - Sintactico: la gramatica revisa que los tokens esten en un orden valido.
   - Semantico: las acciones { ... } de cada regla consultan la tabla de
     simbolos para revisar declaraciones, ambitos, tipos y aridad.

   Compilar:  bison -d parser.y && flex lexer.l && gcc -o slimc parser.tab.c lex.yy.c
   Ejecutar:  ./slimc correcto.c */
%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>

int yylex(void);
void yyerror(const char *mensaje);
extern FILE *yyin;

/* Tabla de simbolos.
   ambito = -1: global; otro valor: indice de la funcion propietaria.
   Una firma conserva los tipos en orden: "ii" significa (int, int);
   su longitud es la aridad. */
enum clase { VARIABLE, PARAMETRO, CONSTANTE, MACRO, FUNCION };
static const char *nombre_clase[] = { "variable", "parametro", "constante", "macro", "funcion" };

static struct {
    char nombre[64], firma[33];
    enum clase clase;
    int tipo, ambito, linea;
} tabla[128];
static int n, actual = -1;

int errores_lexicos;   /* tambien lo usa lexer.l */
static int errores_sintacticos, errores_semanticos;

/* "if" o "while" mientras se analiza su condicion; NULL en otro caso. */
static const char *contexto;

/* Imprime un error semantico; se usa como printf. */
static void error(int linea, const char *formato, ...)
{
    va_list args;
    va_start(args, formato);
    printf("Error semántico en línea %d: ", linea);
    vprintf(formato, args);
    printf(".\n");
    va_end(args);
    ++errores_semanticos;
}
%}

%locations
%define parse.error verbose
%union { char nombre[64]; char lista[33]; int tipo; }

/* El texto entre comillas es el nombre que aparece en los errores. */
%token INCLUDE "#include" DEFINE "#define" CONST "const"
%token INT "int" DOUBLE "double" RETURN "return" MAIN "main" PRINTF "printf"
%token IF "if" ELSE "else" WHILE "while"
%token EQ "==" NE "!=" LE "<=" GE ">=" AND "&&" OR "||"
%token TEXTO "cadena" ENTERO "entero" DECIMAL "decimal"
%token <nombre> ID "identificador"
%type <tipo> tipo literal expresion
%type <lista> argumentos argumentos_opt

/* Precedencia de menor (arriba) a mayor (abajo). */
%left OR
%left AND
%left EQ NE
%left '<' '>' LE GE
%left '+' '-'
%left '*' '/' '%'
%right '!' NEGATIVO

%{
static const char *nombre_tipo(int);
static int declarar(const char *, enum clase, int, int);
static int resolver(const char *, int, int);
static int llamar(const char *, const char *, int);
static void agregar(char *, int);
static void asignar(const char *, int, int);
static void compatible(int, int, int, const char *, const char *);
static int operar(int, char, int, int);
%}

%%

programa:
      preambulo funciones inicio_main cuerpo
        { actual = -1; }
    ;

/* #include, #define y const en cualquier orden y cantidad. */
preambulo:
      /* vacio */
    | preambulo INCLUDE
    | preambulo DEFINE ID literal
        { declarar($3, MACRO, $4, @3.first_line); }
    | preambulo CONST tipo ID '=' literal ';'
        {
            declarar($4, CONSTANTE, $3, @4.first_line);
            compatible($3, $6, @4.first_line, "la constante", $4);
        }
    | preambulo error ';'
        { yyerrok; }
    ;

funciones:
      /* vacio */
    | funciones funcion
    ;

funcion:
      cabecera '(' parametros_opt ')' cuerpo
        { actual = -1; }
    ;

/* Registra la funcion antes de leer sus parametros. */
cabecera:
      tipo ID
        { actual = declarar($2, FUNCION, $1, @2.first_line); }
    ;

inicio_main:
      INT MAIN '(' ')'
        { actual = declarar("main", FUNCION, INT, @2.first_line); }
    ;

parametros_opt:
      /* vacio */
    | parametros
    ;

parametros:
      parametro
    | parametros ',' parametro
    ;

parametro:
      tipo ID
        {
            declarar($2, PARAMETRO, $1, @2.first_line);
            agregar(tabla[actual].firma, $1);
        }
    ;

tipo:
      INT { $$ = INT; }
    | DOUBLE { $$ = DOUBLE; }
    ;

cuerpo:
      '{' sentencias '}'
    ;

sentencias:
      /* vacio */
    | sentencias sentencia
    ;

sentencia:
      tipo ID ';'
        { declarar($2, VARIABLE, $1, @2.first_line); }
    | tipo ID '=' expresion ';'
        {
            declarar($2, VARIABLE, $1, @2.first_line);
            compatible($1, $4, @2.first_line, "la variable", $2);
        }
    | ID '=' expresion ';'
        { asignar($1, $3, @1.first_line); }
    | ID '(' argumentos_opt ')' ';'
        { llamar($1, $3, @1.first_line); }
    | PRINTF '(' TEXTO mas_argumentos ')' ';'
    | RETURN expresion ';'
        { compatible(tabla[actual].tipo, $2, @1.first_line, "el retorno de", tabla[actual].nombre); }
    | si cuerpo
    | si cuerpo ELSE cuerpo
    | mientras cuerpo
    /* Recuperacion: descarta tokens hasta el ';' y sigue analizando. */
    | error ';'
        { yyerrok; contexto = NULL; }
    ;

/* La accion intermedia activa 'contexto' antes de leer la condicion. */
si:
      IF '(' { contexto = "if"; } expresion ')'
        { contexto = NULL; }
    ;

mientras:
      WHILE '(' { contexto = "while"; } expresion ')'
        { contexto = NULL; }
    ;

/* Los argumentos producen sus tipos en orden, como una firma: "id". */
argumentos_opt:
      /* vacio */ { $$[0] = 0; }
    | argumentos { strcpy($$, $1); }
    ;

argumentos:
      expresion
        { $$[0] = 0; agregar($$, $1); }
    | argumentos ',' expresion
        { strcpy($$, $1); agregar($$, $3); }
    ;

mas_argumentos:
      /* vacio */
    | mas_argumentos ',' expresion
    ;

literal:
      ENTERO { $$ = INT; }
    | DECIMAL { $$ = DOUBLE; }
    ;

/* El valor de una expresion es su tipo: INT, DOUBLE o 0 (invalido).
   Con 0 no se repiten errores ya reportados en un operando. */
expresion:
      literal
        { $$ = $1; }
    | ID
        { int i = resolver($1, 0, @1.first_line); $$ = i < 0 ? 0 : tabla[i].tipo; }
    | ID '(' argumentos_opt ')'
        { $$ = llamar($1, $3, @1.first_line); }
    | '(' expresion ')' { $$ = $2; }
    | '-' expresion %prec NEGATIVO { $$ = $2; }
    | '!' expresion { $$ = $2 ? INT : 0; }
    | expresion '+' expresion { $$ = operar($1, '+', $3, @2.first_line); }
    | expresion '-' expresion { $$ = operar($1, '-', $3, @2.first_line); }
    | expresion '*' expresion { $$ = operar($1, '*', $3, @2.first_line); }
    | expresion '/' expresion { $$ = operar($1, '/', $3, @2.first_line); }
    | expresion '%' expresion { $$ = operar($1, '%', $3, @2.first_line); }
    | expresion '<' expresion { $$ = operar($1, '<', $3, @2.first_line); }
    | expresion '>' expresion { $$ = operar($1, '>', $3, @2.first_line); }
    | expresion LE expresion { $$ = operar($1, '<', $3, @2.first_line); }
    | expresion GE expresion { $$ = operar($1, '>', $3, @2.first_line); }
    | expresion EQ expresion { $$ = operar($1, '=', $3, @2.first_line); }
    | expresion NE expresion { $$ = operar($1, '=', $3, @2.first_line); }
    | expresion AND expresion { $$ = operar($1, '&', $3, @2.first_line); }
    | expresion OR expresion { $$ = operar($1, '|', $3, @2.first_line); }
    ;

%%

static const char *nombre_tipo(int tipo)
{
    return tipo == INT ? "int" : tipo == DOUBLE ? "double" : "?";
}

/* Agrega un simbolo al ambito actual; reporta si ya existe ahi. */
static int declarar(const char *nombre, enum clase clase, int tipo, int linea)
{
    for (int i = 0; i < n; ++i)
        if (tabla[i].ambito == actual && !strcmp(tabla[i].nombre, nombre)) {
            if (clase == MACRO)
                error(linea, "macro '%s' ya definida", nombre);
            else
                error(linea, "'%s' ya fue declarado en este ámbito (línea %d)", nombre, tabla[i].linea);
            if (clase != FUNCION) return i;
            /* Analizar el cuerpo duplicado sin alterar la primera firma. */
            nombre = "<funcion duplicada>";
            break;
        }
    if (n == 128) { fputs("Tabla de símbolos llena.\n", stderr); exit(2); }
    strcpy(tabla[n].nombre, nombre);
    tabla[n].firma[0] = 0;
    tabla[n].clase = clase;
    tabla[n].tipo = tipo;
    tabla[n].ambito = actual;
    tabla[n].linea = linea;
    return n++;
}

/* Busca un nombre visible (ambito actual o global). Devuelve su indice o -1. */
static int resolver(const char *nombre, int es_funcion, int linea)
{
    for (int i = n - 1; i >= 0; --i)
        if ((tabla[i].ambito == actual || tabla[i].ambito == -1)
            && !strcmp(tabla[i].nombre, nombre)) {
            if ((tabla[i].clase == FUNCION) == es_funcion) return i;
            error(linea, es_funcion ? "'%s' no es una función" : "'%s' es una función, no una variable", nombre);
            return -1;
        }
    if (es_funcion)
        error(linea, "función '%s' no declarada", nombre);
    else if (contexto)
        error(linea, "variable '%s' no declarada en condición '%s'", nombre, contexto);
    else
        error(linea, "variable '%s' no declarada en el ámbito actual", nombre);
    return -1;
}

static void agregar(char *lista, int tipo)
{
    size_t pos = strlen(lista);
    if (pos == 32) { fputs("Máximo: 32 parámetros o argumentos.\n", stderr); exit(2); }
    lista[pos] = tipo == INT ? 'i' : tipo == DOUBLE ? 'd' : '?';
    lista[pos + 1] = 0;
}

/* Regla de aula: se admite int -> double, pero no double -> int implicito. */
static void compatible(int esperado, int recibido, int linea, const char *que, const char *nombre)
{
    if (esperado == INT && recibido == DOUBLE)
        error(linea, "tipo incompatible en %s '%s' (se esperaba 'int', se recibió 'double')", que, nombre);
}

/* Revisa existencia, aridad y tipos de argumentos. Devuelve el tipo de retorno. */
static int llamar(const char *nombre, const char *args, int linea)
{
    int i = resolver(nombre, 1, linea);
    if (i < 0) return 0;
    const char *firma = tabla[i].firma;
    if (strlen(firma) != strlen(args)) {
        error(linea, "la función '%s' espera %zu argumento(s), pero recibió %zu",
              nombre, strlen(firma), strlen(args));
        return 0;
    }
    int ok = 1;
    for (int k = 0; args[k]; ++k)
        if (args[k] == 'd' && firma[k] == 'i') {
            error(linea, "tipo incompatible en argumento %d de '%s' (se esperaba 'int', se recibió 'double')",
                  k + 1, nombre);
            ok = 0;
        }
    return ok ? tabla[i].tipo : 0;
}

/* nombre = expresion; el destino debe existir, no ser constante y aceptar el tipo. */
static void asignar(const char *nombre, int tipo, int linea)
{
    int i = resolver(nombre, 0, linea);
    if (i < 0) return;
    if (tabla[i].clase == CONSTANTE || tabla[i].clase == MACRO)
        error(linea, "no se puede asignar un valor a la %s '%s'", nombre_clase[tabla[i].clase], nombre);
    else
        compatible(tabla[i].tipo, tipo, linea, "la asignación a", nombre);
}

/* Tipo resultante de una operacion binaria. */
static int operar(int a, char op, int b, int linea)
{
    if (!a || !b) return 0;
    if (op == '%' && (a != INT || b != INT)) {
        error(linea, "el operador %% requiere dos operandos int");
        return 0;
    }
    if (strchr("<>=&|", op)) return INT;   /* relacionales y logicos dan 0 o 1 */
    return (a == DOUBLE || b == DOUBLE) ? DOUBLE : INT;
}

/* Bison escribe "syntax error, unexpected X, expecting Y"; se traduce al imprimir. */
void yyerror(const char *mensaje)
{
    static const char *pares[][2] = {
        { "syntax error, ", "" }, { "syntax error", "error de sintaxis" },
        { "unexpected", "token inesperado" }, { "expecting", "se esperaba" },
        { " or ", " o " }, { "end of file", "fin de archivo" },
    };
    printf("Error sintáctico en línea %d: ", yylloc.first_line);
    while (*mensaje) {
        size_t k, m = 0;
        for (k = 0; k < sizeof pares / sizeof pares[0]; ++k)
            if (!strncmp(mensaje, pares[k][0], m = strlen(pares[k][0]))) break;
        if (k < sizeof pares / sizeof pares[0]) { fputs(pares[k][1], stdout); mensaje += m; }
        else putchar(*mensaje++);
    }
    printf(".\n");
    ++errores_sintacticos;
}

static void imprimir_tabla(void)
{
    printf("\n%-20s %-10s %-7s %-12s %-7s %s\n", "NOMBRE", "CLASE", "TIPO", "AMBITO", "ARIDAD", "CONSTANTE");
    printf("----------------------------------------------------------------------\n");
    for (int i = 0; i < n; ++i) {
        char aridad[8] = "-";
        if (tabla[i].clase == FUNCION)
            snprintf(aridad, sizeof aridad, "%zu", strlen(tabla[i].firma));
        printf("%-20s %-10s %-7s %-12s %-7s %s\n",
               tabla[i].nombre, nombre_clase[tabla[i].clase], nombre_tipo(tabla[i].tipo),
               tabla[i].ambito < 0 ? "global" : tabla[tabla[i].ambito].nombre, aridad,
               tabla[i].clase == CONSTANTE || tabla[i].clase == MACRO ? "si" : "no");
    }
}

int main(int argc, char **argv)
{
    if (argc != 2) { fprintf(stderr, "Uso: %s programa.c\n", argv[0]); return 1; }
    yyin = fopen(argv[1], "r");
    if (!yyin) { perror(argv[1]); return 1; }
    yyparse();
    fclose(yyin);

    imprimir_tabla();
    int total = errores_lexicos + errores_sintacticos + errores_semanticos;
    printf("\nErrores léxicos:     %d\n", errores_lexicos);
    printf("Errores sintácticos: %d\n", errores_sintacticos);
    printf("Errores semánticos:  %d\n", errores_semanticos);
    printf("Resultado: %s\n", total ? "REJECT" : "ACCEPT");
    return total != 0;
}
