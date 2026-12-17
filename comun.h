#pragma once

#include "SymbolTable.h"
#include "TypeTable.h"

#include <iostream>
#include <cstring>
using namespace std;

enum ERR 
{
	LEXICO, 			// lexic error generic
	SINT, 				// syntax error generic
	EOF_, 				// syntax error: reached EOF at the wrong time
	LEXEOF, 			// lexic error: reached EOF wrong (unused?)
	YADECL, 			// redeclaration of symbol
	NODECL,  			// used symbol before declaration
	DIM, 				// array access was attempted with a negative index
	OUTOFMEMORY, 		// out of memory for non-temporary variables
	MAXTMP, 			// reached end of memory for temporary registers
	TOOFEW, 			// array access resulted in array
	TOOMANY, 			// array access resulted in trying to index a basic value
	TOOFEW_PARAMS, 		// function call (printf) specified too few parameters for a format string that required more
	TOOMANY_PARAMS, 	// function call (printf) specified too many parameters for a format string that required less
	FLOATINGINDEX, 		// array access was attempted with a floating value as an index
	NUM, 				// non-numeric expression within arithmetic expression
	TYPES, 				// incompatible types in relational expression
	TYPES_ASIG, 		// incompatible types in assignment
	TYPES_PARAMS 		// incompatible types for parameter
};

typedef struct {
	string lex;
	string prefix;
	unsigned type;
	unsigned th;
    string cod;
    unsigned addr;
    unsigned dbase;
    unsigned row, col;
} TOKEN;

#define YYSTYPE TOKEN

extern bool dbg_lex, dbg_sem, dbg_sym, dbg_typ, dbg_com;

void msgError(const ERR, const TOKEN*);
void msgError(const ERR, const unsigned, const unsigned, const string);
