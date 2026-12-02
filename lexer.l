/* SlimC - Analizador LEXICO (Flex), fase 1.
   Agrupa los caracteres del programa en tokens:
       int total = 5;   -->   INT  ID  '='  ENTERO  ';'
   El parser los pide uno por uno llamando a yylex(). */

/* yylineno: Flex lleva la cuenta de lineas automaticamente. */
%option noyywrap noinput nounput yylineno

/* Estado para leer comentarios multilinea. */
%x COMENTARIO

%{
#include <stdio.h>
#include <string.h>
#include "parser.tab.h"   /* lo genera "bison -d": numeros de token y yylval */

/* Guarda la linea de cada token para que el parser la use (@n.first_line). */
#define YY_USER_ACTION yylloc.first_line = yylineno;

extern int errores_lexicos;   /* definido en parser.y */

static void error_lexico(const char *mensaje)
{
    printf("Error léxico en línea %d: %s.\n", yylineno, mensaje);
    ++errores_lexicos;
}
%}

ID      [a-zA-Z_][a-zA-Z_0-9]*
D       [0-9]
EXP     [eE][+-]?{D}+
REAL    ({D}+"."{D}*|"."{D}+)({EXP})?|{D}+{EXP}

%%
 /* Si varias reglas coinciden, gana el texto mas largo; si empatan,
    la regla escrita primero (por eso "int" va antes que {ID}). */

 /* --- Directivas de preprocesador --- */
"#include"[ \t]*"<"[a-zA-Z_0-9./]+">"  return INCLUDE;
"#define"                              return DEFINE;
"#"{ID}                                error_lexico("directiva de preprocesador desconocida");

 /* --- Palabras reservadas --- */
"int"     return INT;
"double"  return DOUBLE;
"const"   return CONST;
"return"  return RETURN;
"main"    return MAIN;
"printf"  return PRINTF;
"if"      return IF;
"else"    return ELSE;
"while"   return WHILE;

 /* --- Operadores de dos caracteres --- */
"=="  return EQ;
"!="  return NE;
"<="  return LE;
">="  return GE;
"&&"  return AND;
"||"  return OR;

 /* --- Numeros, identificadores y cadenas --- */
{REAL}  return DECIMAL;
{D}+    return ENTERO;
{ID}  {
    /* el parser recibe el nombre en yylval.nombre */
    if (yyleng >= (int)sizeof yylval.nombre)
        error_lexico("identificador demasiado largo");
    strncpy(yylval.nombre, yytext, sizeof yylval.nombre - 1);
    yylval.nombre[sizeof yylval.nombre - 1] = 0;
    return ID;
}
\"([^\"\\\n]|\\.)*\"  return TEXTO;
\"([^\"\\\n]|\\.)*    error_lexico("cadena sin cerrar");

 /* --- Comentarios y espacios: se ignoran --- */
"//"[^\n]*           ;
"/*"                 BEGIN(COMENTARIO);
<COMENTARIO>"*/"     BEGIN(INITIAL);
<COMENTARIO>\n|.     ;
<COMENTARIO><<EOF>>  { error_lexico("comentario sin cerrar"); return 0; }
[ \t\r\n]+           ;

 /* --- Operadores de un caracter: el caracter es el token --- */
[-+*/%=(){};,<>!]  return yytext[0];

 /* --- Cualquier otro caracter es un error lexico --- */
.  {
    char mensaje[48];
    snprintf(mensaje, sizeof mensaje, "carácter no reconocido '%s'", yytext);
    error_lexico(mensaje);
}
%%
