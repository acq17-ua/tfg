%token _main _int _float _boolean _printf _scanf _if _else _while _for _id _nentero _nreal _boolval
%token _coma _pyc _pari _pard
%token _opeq _oprel _opas _opmd _asig _ref _cori _cord _llavei _llaved
%token _format _incrdecr

%nonassoc _ifx
%nonassoc _else

%{
	#include "comun.h"
	#include <sstream>
	#include <fstream>
	#include <regex>

	string output_filename = "./outputs.ll";

	int yyerror(char* s);
	extern int col, row, eof;

	extern int yylex();
	extern char* yytext;
	extern FILE* yyin;

	bool dbg_lex=false, dbg_sem=false, dbg_sym=false, dbg_typ=false, dbg_com=false;

	enum DVAR_LOCATION
	{
		out_function,
		in_function
	};
	
	/* MAX_SYM = 16000
	 * MAX_TMP = 10000
	*/

	SymbolTable tsym(16000);
	Registry temp(10000);
	TypeTable ttypes;

	// did we use these functions? if so, an import will be added at the end of the generated code
	bool PRINTF = false, SCANF = false;

	// Registros de los tipos basicos, para agilizar
	const Register  BOOL_R 	= { BOOL, 1, false};
	const Register    CH_R 	= { CHAR, 1, false};
	const Register   INT_R 	= {  INT, 4, false};
	const Register    FP_R 	= {FLOAT, 4, false};
	const Register 	DOUB_R  = {DOUBLE,8, false};
	// y punteros
	const Register pBOOL_R 	= { BOOL, 1, true};
	const Register   pCH_R 	= { CHAR, 1, true};
	const Register  pINT_R 	= {  INT, 4, true};
	const Register   pFP_R 	= {FLOAT, 4, true};
	const Register pDOUB_R  = {DOUBLE,8, true};

	const string j = "\n\t";

	string parse_literal_string(string& full, unsigned& true_str_len)
	{
		string parsed = "";
		true_str_len = full.length()-1;

		size_t i = 0;
		while( full[i] != '\0' )
		{
			// retreive %d, %f...
			if( full[i] == '%' )
				parsed += full[i+1];

			// swap \n out for \0A
			else if( full[i] == '\\' && full[i+1] == 'n' )
			{
				full[i+1] = '0';
				full.insert(i+2, "A");
				true_str_len--;
			}
			i++;
		}

		if(dbg_sem)
		{
			fprintf(stderr, "parsed format string \"%s\": \"%s\" (%d)\n", full.c_str(), parsed.c_str(), (int)parsed.length());
		}
	

		return parsed;
	}

	constexpr unsigned k( unsigned a, unsigned b ) { return ( a<<8 | b ); }
	
	bool compatible_param_for_format( char c, unsigned type )
	{
		bool is_int = ( type == INT || type == BOOL );
		bool is_fp  = ( type == FLOAT || type == DOUBLE );

		switch(c)
		{
			case 'd':
				return is_int;
			case 'f':
				return is_fp;
			default:
				fprintf(stderr, "IMPLEMENTATION ERROR: So somehow you gave me a format char that was '%c' which, dude, we didnt implement that.\n", c);
				exit(-1);
		}

	}

	string getelementptr( const unsigned src_type, const string ref, const string indexer )
	{
		string aux = ttypes.signature(src_type);

		aux = "getelementptr " + aux + ", " + aux + "* " + ref + ", i64 0, i32 " + indexer + j;
		return aux;

	}

	string alloc( const string& dst, const unsigned type )
	{
		string cod = dst + " = alloca " + ttypes.signature(type) + j;
		return cod;

	}

	string tmp( const Register r, const TOKEN* y )
	{
		if( !temp.space_for(r) )
		{
			msgError(ERR::MAXTMP, y);
			exit(-1);
		}
		return temp.new_tmp(r);
	}

	string tmp( unsigned type, bool pointer, const TOKEN* y )
	{
		Register r = { 	type,
						ttypes.t.at(type).size,
						pointer
						};

		if( !temp.space_for(r) )
		{
			msgError(ERR::MAXTMP, y);
			exit(-1);
		}

		return temp.new_tmp(r);
	}

	string derref(const string& src, string& dst, const unsigned src_type, const TOKEN* y)
	{
		// if u gave me a literal value
		if( src[0] != '%' )
		{
			dst = src;
			return "";
		}

		// if you gave me a symbol or register that wasnt a pointer
		if( !temp.is_pointer(src) )
		{
			dst = src;
			return "";
		}
		 
		
		if( dbg_sem )
			fprintf(stderr, "Derref did: src = '%s' ", src.c_str());

		string sign = ttypes.signature(src_type);

		printf("%s %d\n", sign.c_str(), src_type);
		string cod = " = load " + sign + ", " + sign + "* " + src + j;

		dst = tmp(src_type, false, y);

		cod = dst + cod;

		if( dbg_sem )
		{
			fprintf(stderr, "Derref'd: '%s' -> '%s' | type = %d\n", src.c_str(), dst.c_str(), src_type);
		}

		return cod;
	}

	string bool2int( string& reg, const TOKEN* y )
	{
		string cod = " = zext " + ttypes.signature(BOOL) + " " + reg + " to " + ttypes.signature(INT) + j;
		reg = tmp(INT, false, y);
		cod = reg + cod;
		return cod;
	}

	string fp2double( string& reg, const TOKEN* y )
	{
		string cod = " = fpext float " + reg + " to " + ttypes.signature(DOUBLE) + j;
		reg = tmp(DOUBLE, false, y);
		cod = reg + cod;
		return cod;
	}

	string double2fp( string& reg, const TOKEN* y )
	{
		string cod = " = fptrunc double " + reg + " to " + ttypes.signature(FLOAT) + j;
		reg = tmp(FLOAT, false, y);
		cod = reg + cod;
		return cod;
	}

	string int2double( string& reg, const TOKEN* y )
	{
		string cod = " = sitofp " + ttypes.signature(INT) + " " + reg + " to " + ttypes.signature(DOUBLE) + j;
		reg = tmp(DOUBLE, false, y);
		cod = reg + cod;
		return cod;
	}

	string int2fp( string& reg, const TOKEN* y )
	{
		string cod = " = sitofp " + ttypes.signature(INT) + " " + reg + " to " + ttypes.signature(FLOAT) + j;
		reg = tmp(FLOAT, false, y);
		cod = reg + cod;
		return cod;
	}

	string fix_types( TOKEN* l, TOKEN* r, unsigned& final_type, TOKEN* y )
	{
		/*
				i*i = i
				i*b = i
				i*f = f

				f*f = f
				f*i = f
				f*b = f

				b*b = i
				b*i = i
				b*f = f
		*/

		string cod, aux;

		if( temp.is_pointer(l->lex) )
			cod += derref( l->lex, l->lex, l->type, y );

		if( temp.is_pointer(r->lex) )
			cod += derref( r->lex, r->lex, r->type, y );

		switch( k(l->type, r->type) )
		{
			case k(INT, INT):
			case k(BOOL, BOOL):
				// peace and love on planet Earth
				final_type = l->type;
				return cod;

			case k(FLOAT, FLOAT):
				cod += fp2double(l->lex, y);
				cod += fp2double(r->lex, y);
				final_type = DOUBLE;
				return cod;

			case k(INT, BOOL):

				cod += bool2int(r->lex, y);
				final_type = INT;
				return cod;

			case k(INT, FLOAT):

				cod += int2double(l->lex, y);
				cod += fp2double(r->lex, y);
				final_type = DOUBLE;
				return cod;

			case k(BOOL, INT):

				cod += bool2int(l->lex, y);
				final_type = INT;
				return cod;
				

			case k(BOOL, FLOAT):

				cod += bool2int(l->lex, y);
				cod += int2double(l->lex, y);
				cod += fp2double(r->lex, y);
				final_type = DOUBLE;
				return cod;

			case k(FLOAT, INT):

				cod += fp2double(l->lex, y);
				cod += int2double(r->lex, y);
				final_type = DOUBLE;
				return cod;

			case k(FLOAT, BOOL):

				cod += fp2double(l->lex, y);
				cod += bool2int(r->lex, y);
				cod += int2double(r->lex, y);
				final_type = DOUBLE;
				return cod;

			default:
				fprintf(stderr, "BUG: YOOOUU trieed to fix the types for an operation and you gave me l-%d | r-%d.\nwhat the fuck :(\n", l->type, r->type);
				exit(-1);
		}
		return "";

	}

	string arithmetic( string& dst, TOKEN* l, TOKEN* r, string op, unsigned& final_type, TOKEN* y )
	{
		string cod = "";
		
		cod += fix_types(l, r, final_type, y);
		
		dst = tmp( final_type, false, y );

		cod += dst + " = ";

		if( final_type == DOUBLE )
			cod += "f";

		cod += op + " " + ttypes.signature(final_type) + " " + l->lex + ", " + r->lex + j;

		if( final_type == DOUBLE ) {
			cod += double2fp( dst, y );
			final_type = FLOAT;
		}
		
		return cod;
	}

	string relational( string& dst, TOKEN* l, TOKEN* r, string op, unsigned& final_type, TOKEN* y )
	{
		string cod = "";
		
		cod += fix_types(l, r, final_type, y);
		
		dst = tmp( BOOL, false, y );

		cod += dst + " = ";

		if( final_type == BOOL || final_type == INT )
			cod += "icmp s";
		
		if( final_type == FLOAT || final_type == DOUBLE )
			cod += "fcmp o";
		
		cod += op + " " + ttypes.signature(final_type) + " " + l->lex + ", " + r->lex + j;

		final_type = BOOL;
		
		return cod;
	}

%}

%%
	S 			: 	{
						$$.addr = DVAR_LOCATION::out_function;
						$$.prefix = "";
					}
					FVM
					{
						$$.cod = "";

						if( dbg_com )
							$$.cod = "; S -> FVM\n";

						$$.cod += $2.cod;

						if( PRINTF )
							$$.cod += "declare i32 @printf(i8* noundef, ...)\n";
						if( SCANF )
							$$.cod += "declare i32 @scanf(i8* noundef, ...)\n";
						
						if( dbg_com )
							$$.cod += "; /S -> FVM\n";

						fprintf(stderr, "\n--------\nTRANSLATION\n--------\n%s\n-----------\n", $$.cod.c_str());

						fprintf(stderr, "Writing into file...\n");
						ofstream o(output_filename);
						o << $$.cod;
						o.close();
						fprintf(stderr, "Translation saved at %s\n", output_filename.c_str());
					}
				;

	FVM 		: 	DVar
					{
						$$.prefix = $0.prefix;
					}
					FVM
					{	
						$$.cod = "";

						if( dbg_com )
							$$.cod = "; FVM -> DVar DVM\n";

						$$.cod += $1.cod + $3.cod;
						
						if( dbg_com )
							$$.cod += "; / FVM -> DVar DVM\n";

						if( dbg_sem )
							fprintf(stderr, "{FVM-1} : \"%s\"\n", $$.cod.c_str());
					}

 				| 	_int 
					_main 
					_pari 
					_pard 
					{
						$$.prefix = $0.prefix + "main_";
					}
					Bloque
					{
						$$.cod = "";

						if( dbg_com )
							$$.cod = "; int main() Bloque\n";

						$$.cod += "define i32 @main()\n" + $6.cod;

						if( dbg_com )
							$$.cod += "; / int main() Bloque\n";

						if( dbg_sem )
							fprintf(stderr, "{FVM-2} : \"%s\"\n", $$.cod.c_str());
					}
				;

	Tipo 		: 	_int
					{
						$$.type = INT;
						if( dbg_sem )
							fprintf(stderr, "{Tipo-1} : \"%d\"\n", $$.type);
					}

 				| 	_float
					{
						$$.type = FLOAT;
						if( dbg_sem )
							fprintf(stderr, "{Tipo-2} : \"%d\"\n", $$.type);
					}

				| 	_boolean
					{
						$$.type = BOOL;
						if( dbg_sem )
							fprintf(stderr, "{Tipo-3} : \"%d\"\n", $$.type);
					}
				;

	Bloque 		: 	_llavei
					{
						/*
						OPEN SCOPE
						*/
						tsym = SymbolTable(&tsym);
						temp = Registry(&temp);

						$$.prefix = $0.prefix; // para BDecl: le damos el nombre de la funcion. En este caso main.
					}
					BDecl
					SeqInstr 
					_llaved
					{
						/*
						CLOSE SCOPE
						*/
						tsym = *(tsym.parent);
						temp = *(temp.parent);

						$$.cod = "";
						if( dbg_com )
							$$.cod = "; Bloque -> { BDecl SeqInstr }\n";
	
						$$.cod += "{" + j + $3.cod + $4.cod + j + "ret i32 0\n}\n";

						if( dbg_com )
							$$.cod += "; / Bloque -> { BDecl SeqInstr }\n";

						if( dbg_sem )
							fprintf(stderr, "{Bloque} : \"%s\"\n", $$.cod.c_str());
					}
				;

	BDecl 		: 	BDecl
					{
						$$.addr = DVAR_LOCATION::in_function;
						$$.prefix = $0.prefix;
					}
					DVar
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "; BDecl -> BDecl DVar" + j;

						$$.cod += $1.cod + $3.cod;

						if( dbg_com )
							$$.cod += "; / BDecl -> BDecl DVar" + j;

						if( dbg_sem )
							fprintf(stderr, "{BDecl} : \"%s\"\n", $$.cod.c_str());
						
					}

		 		| 	%empty
					{
						if( dbg_com )
							$$.cod = "; -  BDecl -> empty" + j;
						if( dbg_sem )
							fprintf(stderr, "{BDecl-empty} : \"%s\"\n", $$.cod.c_str());
					}
				;

	DVar 		: 	Tipo
					{
						$$.addr = $0.addr; 	// DVAR_LOCATION
						$$.th = $1.type; 		// tipo int, float
						$$.prefix = $0.prefix;
						//printf("DVar pasa abajo th = %d\n", $$.th);
					}
					LIdent 
					_pyc
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "; DVar -> Tipo LIdent;" + j;
						
						$$.cod += $3.cod;
						
						if( dbg_com )
							$$.cod += "; / DVar -> Tipo LIdent;" + j;
						if(dbg_sem)
							fprintf(stderr, "{DVar} : \"%s\"\n", $$.cod.c_str());
					}
				;

	LIdent 		: 	LIdent
					_coma
					{
						$$.addr = $0.addr; 	// DVAR_LOCATION
						$$.th = $0.th; 		// tipo int, float
						$$.prefix = $0.prefix;
						//printf("Lident pasa abajo th %d\n", $$.th);
					}
					Variable
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "; LIdent -> LIdent, Variable" + j;

						$$.cod += $1.cod + $4.cod;

						if( dbg_com )
							$$.cod += "; / LIdent -> LIdent, Variable" + j;
						if(dbg_sem)
							fprintf(stderr, "{LIdent-1} : \"%s\"\n", $$.cod.c_str());
					}
	
	 			| 	Variable
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod += "; LIdent -> Variable" + j;

						$$.cod = $1.cod;

						if( dbg_com )
							$$.cod += "; / LIdent -> Variable" + j;
						if(dbg_sem)
							fprintf(stderr, "{LIdent-2} : \"%s\"\n", $$.cod.c_str());
					}
				;

	Variable 	: 	_id
					{
						$$.th = $0.th;		// tipo int, float
						//printf("Variable pasa abajo th = %d\n",$$.th);
					}
					V
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "\n; Variable -> _id V" + j;

						if( dbg_typ )
						{
							fprintf(stderr, "typetable at {{Variable}}\n%s\n", ttypes.str().c_str());
						}

						if( $0.addr == DVAR_LOCATION::in_function )
						{
							Symbol s( 	$1.lex,
										"%" + $0.prefix + $1.lex,
										$3.type,
										//nextAddr++,
										ttypes.t.at($3.type).size);
							
							$$.cod += alloc(s.trans, s.type);
							
							//$$.cod = s.trans + " = alloca " + $3.cod + "\n";

							if( !tsym.set(s) ) 
							{
								msgError(ERR::YADECL, &$1);
								exit(-1);
							}
						}

						else if( $0.addr == DVAR_LOCATION::out_function )
						{
							Symbol s( 	$1.lex,
										"@" + $0.prefix + $1.lex,
										$3.type,
										//nextAddr++,
										ttypes.t.at($3.type).size);

							$$.cod = s.trans + " = private global " + ttypes.signature($3.type);
	
							if( ! ttypes.t.at($3.type).array ) 		
								$$.cod += " 0\n";
							
							else 	
								$$.cod += " zeroinitializer\n";

							if( !tsym.set(s) )
							{
								msgError(ERR::YADECL, &$1);
								exit(-1);
							}
						}
						else
						{
							fprintf(stderr, "Variable found an impossible DVAR_LOCATION value (%d). Please contact the police.\n", $0.addr);
							exit(-1);
						}

						if( dbg_com )
							$$.cod += "\n; / Variable -> _id V" + j;

						if(dbg_sem)
							fprintf(stderr, "{Variable} : \"%s\"\n", $$.cod.c_str());

						if(dbg_typ) {
							
							fprintf(stderr, "Type table :\n\"%s\"\n", ttypes.str().c_str());
						}
					}
				;

	V 			: 	%empty
					{
						$$.type = $0.th; // tipo int, float

						if( dbg_com )
							$$.cod += "\n; -  V -> empty" + j;

						if(dbg_sem)
							fprintf(stderr, "{V-empty} : type = %d \n\"%s\"\n", $$.type, $$.cod.c_str());
					}
				
				| 	_cori
					_nentero
					_cord
					{
						int dim = stoi(($2.lex));
						if( dim < 1 )
						{
							msgError(ERR::DIM, &$2);
							exit(-1);
						}

						$$.th = $0.th;
						//printf("V de dimension %d pasa abajo type=%d\n", dim, $$.th);
					}
					V
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "\n; -  V -> [nentero]" + j;

						// pass final type back up

						printf("stoi recibe %s\n", $2.lex.c_str());
						int dim = stoi($2.lex);
						$$.type = ttypes.create( dim, $5.type );


						if(dbg_typ)
						{
							fprintf(stderr, "[[FULL]] TypeTable now:\n=======\n%s=======\n", ttypes.str().c_str());
						}

						if(dbg_sem)
							fprintf(stderr, "{V} : \"%s\"\n", $$.cod.c_str());
					}
				;

	SeqInstr 	: 	SeqInstr
					Instr
					{
						$$.cod = $1.cod + $2.cod;

						if( dbg_sem )
							fprintf(stderr, "{SeqI - SeqI I} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}

				| 	%empty
					{
						$$.cod = "";

						if( dbg_com )
							$$.cod = "\n; SeqInstr -> empty" + j;

						if( dbg_sem )
							fprintf(stderr, "{SeqI - empty} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}
				;

	Instr 		: 	_pyc
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "\n; Instr -> ;" + j;

						if( dbg_sem )
							fprintf(stderr, "{I - empty} : \n\"\n%s\n\"\n", $$.cod.c_str());

					}
				
				| 	Bloque
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "\n; Instr -> Bloque" + j;

						$$.cod += $1.cod;

						if( dbg_com )
							$$.cod += "; / Instr -> Bloque" + j;

						if( dbg_sem )
							fprintf(stderr, "{I - Bloque} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}

				| 	Reference
					_asig
					Expr
					_pyc
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "\n; Instr -> Ref = Expr;" + j;

						$$.cod += $1.cod + $3.cod;

						string type_from = ttypes.t.at($3.type).signature;
						string type_to = ttypes.t.at($1.type).signature;

						if(dbg_sem)
						{
							fprintf(stderr, "Assign types: (%s) = (%s)", type_to.c_str(), type_from.c_str());
						}

						// fix_types can't deal with this because in this case, only the right operand should be changed
						switch( k($1.type, $3.type) )
						{
							case k(INT,INT):
							case k(FLOAT,FLOAT):
							case k(BOOL,BOOL):
								// peace and love on planet Earth
								break;
							
							case k(INT,BOOL):
								$$.cod += bool2int( $3.lex, &yylval );
								type_from = type_to;
								break;
							
							case k(FLOAT,BOOL):
								$$.cod += bool2int( $3.lex, &yylval );
								$$.cod += int2fp( $3.lex, &yylval );
								type_from = type_to;
								break;
							
							case k(FLOAT,INT):
								$$.cod += int2fp( $3.lex, &yylval );
								type_from = type_to;
								break;
							
							default:
								printf("(!) Types for assignment: %d and %d\n", $1.type, $3.type );
								msgError(ERR::TYPES_ASIG, &$2);
								exit(-1);
								
						}

						$$.cod += "store " + type_from + " " + $3.lex + ", " + type_to + "* " + $1.lex + j;

						if( dbg_com )
							$$.cod += "; / Instr -> Ref = Expr;" + j;

						if( dbg_sem )
							fprintf(stderr, "{I - Reference = Expr} : \n\"\n%s\n\"\n", $$.cod.c_str());

					}

				| 	_printf
					_pari
					_format
					_coma
					{
						// lista de parametros con la forma d*f*
						$$.cod = parse_literal_string($3.lex, $3.th);
						$$.th = $$.cod.length();    // numero total de parametros requeridos
					}
					Format_Expr
					{
						if( $4.th > $6.type )
						{
							//printf("errored out with ")
							 msgError(ERR::TOOFEW_PARAMS, &yylval);
							 exit(-1);
						}
					}
					_pard
					_pyc
					{
						PRINTF = true;

						$$.cod = "";
						if( dbg_com )
							$$.cod = "\n; Instr -> printf(" + $5.cod + ", FE);" + j;

						$$.cod += $6.cod;

						// build string
						unsigned format_type = ttypes.create($3.th, CHAR);
						
						string t_string = tmp(format_type, true, &yylval);
						string t_pointertostart = tmp(pCH_R, &yylval);

						$$.cod += alloc( t_string, format_type );

						/*
						string t1, t2;
						$$.cod += alloc(format_type, true, t1, &yylval);
						$$.cod += alloc(pCH_R, t2, &yylval);
						$$.cod += t1 + " = alloca " + ttypes.signature(format_type) + "\n" 			// reservar para la cadena
						*/

						$$.cod += "store " + ttypes.signature(format_type) + " c" + $3.lex; 		// $3.lex ya tiene las comillas 

						$$.cod.insert($$.cod.length()-1, "\\00"); // LLVM requiere el caracter nulo explicito
						
						$$.cod += ", " + ttypes.signature(format_type, true) + " " + t_string + j;
						
						$$.cod += t_pointertostart + " = " + getelementptr(format_type, t_string, "0");

						//$$.cod += func_call("@printf", )
						// TODO
						// pasar los parametros es complicaete porque cada uno tiene su traducción (un registro)
						// y ademas hay que pasar su info de alguna manera a las funciones para que comprueben que son correctos

						tmp(INT_R, &yylval);
						$$.cod += "call i32 (i8*, ...) @printf(i8* " + t_pointertostart + ", " + $6.lex + ")" + j;

						if( dbg_com )
							$$.cod += "; / Instr -> printf(" + $5.cod + ", FE);" + j;

						if( dbg_sem )
							fprintf(stderr, "{I - printf} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}

				| 	_scanf
					_pari
					_format
					{
						$$.cod = parse_literal_string($3.lex, $3.th);
						$$.th = $$.cod.length();    // numero total de caracteres
					}
					_coma
					Format_Ref
					{
						if( $3.th > $6.type )
						{
							 msgError(ERR::TOOFEW_PARAMS, &yylval);
							 exit(-1);
						}
					}
					_pard
					_pyc
					{
						$$.cod = "SCANF NOT IMPLEMENTED\n";

						if( dbg_sem )
							fprintf(stderr, "{I - scanf} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}


				| 	_if
					_pari
					Expr
					_pard
					Instr
					%prec _ifx
					{
						$$.cod = "IFX NOT IMPLEMENTED\n";

						if( dbg_sem )
							fprintf(stderr, "{I - ifx} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}

				| 	_if
					_pari
					Expr
					_pard
					Instr
					_else
					Instr
					{
						$$.cod = "IFELSE NOT IMPLEMENTED\n";

						if( dbg_sem )
							fprintf(stderr, "{I - ifelse} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}
				;

	Format_Expr 	: 	%empty
					{
						// esto NO es el caso base!
						// es el caso TRIVIAL en el que no hay que hacer nada
						// no hay cadena de formato, es un printf sin parametros

						$$.th = 0;
						if( $0.th > $$.th )
						{
							// toofew (in fact none), error out
							msgError(ERR::TOOFEW_PARAMS, &yylval);
							exit(-1);
						}

						if( dbg_com )
							$$.cod = "; -  FE -> empty" + j;
						$$.lex = "";

						if( dbg_sem )
							fprintf(stderr, "{FE - empty} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}
				



				|	Expr
					{
						// ESTO es el caso base

						$$.cod = "";
						if( dbg_com )
							$$.cod = "; FE -> Expr" + j;
						
						$$.th = 1; 	// indicates how many parameters have been received
									// and doubles as an index in the parameter string "dfdfdfdf"

						$$.cod += $1.cod;
						$$.type = $1.type;

						$$.cod += derref( $1.lex, $$.lex, $1.type, &yylval );

						if( $$.type == FLOAT ) 
						{
							$$.cod += fp2double($$.lex, &yylval);
							$$.type = DOUBLE;
						}

						$$.lex = ttypes.signature($$.type) + " " + $$.lex;

						// if none were needed and you gave me 1, toomany
						if( $0.th == 0 )
						{
							fprintf(stderr, "(!) {FE - FE,E} : param count -> %d of %d\n", $$.th, $0.th);
							msgError(ERR::TOOMANY_PARAMS, &yylval);
							exit(-1);
						}

						// mismatched types
						if( !compatible_param_for_format($0.cod[$$.th-1], $1.type) )
						{
							fprintf(stderr, "(!) Expected type %c but got %d\n", $0.cod[$$.th-1], $1.type);
							msgError(ERR::TYPES_PARAMS, &yylval);
							exit(-1);
						}

						if( dbg_com )
							$$.cod += "; / FE -> Expr" + j;

						if( dbg_sem )
						{
							fprintf(stderr, "{FE - E} : Expr (%d) '%s' for param %d/%d \"%c\"\n", $1.type, $1.lex.c_str(), $$.th, (int)$0.cod.length(), $0.cod[$$.th-1]);
						}
					}





				| 	Format_Expr
					_coma
					{
						// one too many parameters
						if( $1.th >= $0.th )
						{
							msgError(ERR::TOOMANY_PARAMS, &yylval);
							exit(-1);
	 					}
					}
					Expr
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "; FE -> FE, Expr" + j;

						$$.cod += $1.cod + $4.cod;				
		
						// printf cannot receive a pointer

						$$.cod += derref($4.lex, $4.lex, $4.type, &yylval ); // stores new name in $4.lex and changes type

						$$.type = $4.type;
						$$.lex = $4.lex;

						printf("expr %s (%d)\n", $4.lex.c_str(), $$.type );

						if( $$.type == FLOAT ) 
						{
							printf("it is my understanding that %s is of type FLOAT (%d)\n", $$.lex.c_str(), $$.type);
							$$.cod += fp2double($$.lex, &yylval);
							$$.type = DOUBLE;
						}
						
						$$.lex = ttypes.signature($$.type) + " " + $$.lex;

						if( !compatible_param_for_format($0.cod[$$.th], $$.type) )
						{
							// mismatched types
							// semantic error
							fprintf(stderr, "Types given: %d and %c\n", $$.type, $0.cod[$$.th]);
							msgError(ERR::TYPES_PARAMS, &yylval);
							exit(-1);
						}

						$$.th = $1.th + 1;
						$$.lex = $1.lex + ", " + $$.lex;

						if( dbg_com )
							$$.cod += "; / FE -> FE, Expr" + j;

						if( dbg_sem )
							fprintf(stderr, "{FE - FE,E} : param count -> %d of %d\n\"\n%s\n\"", $$.th, $0.th, $$.cod.c_str());

					}
				;
	
	Format_Ref 	: 	Reference

				| 	Format_Ref
					_coma
					Reference
				;

	Expr 		: 	Expr
					_oprel
					Esimple
					{
						// Expr deberia devolver el registro en el que guarda su resultado directo, ya habiendo hecho un load
						$$.cod = "";
						if( dbg_com )
							$$.cod = "; Expr -> Expr oprel Esimple" + j;

						$$.cod += $1.cod + $3.cod;
						$$.cod += relational( $$.lex, &$1, &$3, $2.cod, $$.type, &yylval );

						if( dbg_com )
							$$.cod += "; / Expr -> Expr oprel Esimple" + j;
						
						if( dbg_sem )
							fprintf(stderr, "{Expr - E oprel Es} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}

				| 	Esimple
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "; Expr -> Esimple" + j;

						$$.lex = $1.lex;
						$$.cod += $1.cod;
						$$.type = $1.type;

						if( dbg_com )
							$$.cod += "; / Expr -> Esimple" + j;

						if( dbg_sem )
							fprintf(stderr, "{Expr - Esimple} : {type=%d | lex=%s}\n\"\n%s\n\"\n", $$.type, $$.lex.c_str(), $$.cod.c_str());
					}
				;

	Esimple 	: 	Esimple
					_opas
					Term
					{
						$$.cod = j;
						$$.cod += $1.cod + $3.cod;
						$$.cod += arithmetic( $$.lex, &$1, &$3, $2.cod, $$.type, &yylval );

						if( dbg_com )
							$$.cod += "; / Esimple -> Esimple opas Term" + j;

						if( dbg_sem )
							fprintf(stderr, "{Esimple - opas} : \n\"\n%s\n\"\n", $$.cod.c_str());
					}

				| 	Term
					{
						$$.cod = j;
						$$.lex = $1.lex;
						$$.cod += $1.cod;
						$$.type = $1.type;

						if( dbg_com )
							$$.cod += "; / Esimple -> Term" + j;

						if( dbg_sem )
							fprintf(stderr, "{Esimple - T} : {type=%d | lex=%s}\n\"\n%s\n\"\n", $$.type, $$.lex.c_str(), $$.cod.c_str());
					}
				;
	
	Term 		: 	Term	
					_opmd
					Factor
					{
						$$.cod = j;
						$$.cod += $1.cod + $3.cod;
						$$.cod += arithmetic( $$.lex, &$1, &$3, $2.cod, $$.type, &yylval );

						if( dbg_com )
							$$.cod += "; / Term -> " + $1.lex + " " + $2.cod + $3.lex + j;

						if( dbg_sem )
							fprintf(stderr, "{T - opmd} : type = %d \n\"\n%s\n\"\n", $$.type, $$.cod.c_str());
					}

				| 	Factor
					{
						$$.cod = j;
						$$.lex = $1.lex;
						$$.cod += $1.cod;
						$$.type = $1.type;

						if( dbg_com )
							$$.cod += "; / Term -> (" + to_string($$.type) + ") " + $$.lex + j;

						if( dbg_sem )
							fprintf(stderr, "{T - F} : {type=%d | lex=%s}\n\"\n%s\n\"\n", $$.type, $$.lex.c_str(), $$.cod.c_str());
					}
				;

	Factor		: 	Reference
					{
						$$.cod = j;
						$$.lex = $1.lex;
						$$.cod += $1.cod;
						$$.type = $1.type;

						if( dbg_com )
							$$.cod += "; / F -> (" + to_string($$.type) + ") " + $$.lex + j;

						if( dbg_sem )
							fprintf(stderr, "{F Ref} : {type=%d | lex=%s}\n\"\n%s\n\"\n", $$.type, $$.lex.c_str(), $$.cod.c_str());
					}
				
				| 	_nentero
					{
						$$.lex = $1.lex;   						// register with final result

						if( dbg_com )
							$$.cod = "; -  Factor -> (int) " + $$.lex + j; 		// aqui iria el codigo que hizo falta para mover ese valor a un registro,
																// pero la idea es usarlo directamente sin un middleman, por eso esto queda vacio
						$$.type = INT;

						if( dbg_sem )
							fprintf(stderr, "{F n-entero} : {type=%d | lex=%s}\n\"\n%s\n\"\n", $$.type, $$.lex.c_str(), $$.cod.c_str());
					}

				| 	_nreal
					{
						//$$.lex = tmp(FP_R, &yylval);
	
						$$.lex = $1.lex;
						// LLVM es extremadamente quejica con los literales flotantes
						// hay que recogerlos como double y luego dejarle a el que se aclare para pasarlo a float
						//$$.cod = $$.lex + " = fptrunc double " + $1.lex + " to float\n"; 
 						$$.type = FLOAT;
						
						if( dbg_com )
							$$.cod = "; -  Factor -> (float) " + $$.lex + j; 

						if( dbg_sem )
							fprintf(stderr, "{F n-real} : (lex) \" %s\"\n", $$.lex.c_str());
					}

				|	_boolval
					{
						$$.lex = ( $1.lex == "true" ) ? "1" : "0"; 
						$$.type = BOOL;

						if( dbg_com )
							$$.cod = "; -  Factor -> (bool) " + $$.lex + j; 

						if( dbg_sem )
							fprintf(stderr, "{F boolean} : (lex) \" %s\"\n", $$.lex.c_str());
					}

				| 	_pari
					Expr
					_pard
					{
						if( dbg_com )
							$$.cod = "; Factor -> (Expr)" + j; 

						$$.lex = $2.lex;
						$$.cod += $2.cod;
						$$.type = $2.type;

						if( dbg_com )
							$$.cod += "; / Factor -> (Expr)" + j; 

						if( dbg_sem )
							fprintf(stderr, "{F (Expr)} : \"%s\"\n", $$.cod.c_str());
					}

				;

	Reference 	: 	Ref
					{
						if( ttypes.t.at($1.type).array ) 
						{
							msgError(ERR::TOOFEW, &yylval);
							exit(-1);
						}

						$$.lex = $1.lex;  // where the result is stored
						$$.cod = $1.cod; /**/
						$$.type = $1.type;

						if( dbg_sem )
							fprintf(stderr, "{Reference} : {type=%d | lex=%s} \n\"\n%s\n\"\n", $$.type, $$.lex.c_str(), $$.cod.c_str());
					}
				;

	Ref 		: 	_id
					{
						const Symbol* s = tsym.get($1.lex);
						
						if ( !s )
						{
							msgError(ERR::NODECL, &$1);
							exit(-1);
						}

						$$.type = s->type;

						/* Type signature that LLVM always needs before a register name
							i32
							[2 x i32]
							[3 x [2 x i32]]
						*/
						// $$.prefix = ttypes.t.at(s->type).signature;

						/* Register name
							%1
							%myvar
							@abc
						*/
						$$.lex = s->trans;

						if( dbg_com )
							$$.cod = "; -  Ref -> id" + j;

						if( dbg_sem )
							fprintf(stderr, "{Ref end} : \"%s\"\n", $$.lex.c_str());
					}

				| 	Ref
					_cori
					{
						if( !ttypes.t.at($1.type).array )
						{
							msgError(ERR::TOOMANY, &$2);
							exit(-1);
						}
					}
					Esimple
					_cord
					{
						$$.cod = "";
						if( dbg_com )
							$$.cod = "; Ref -> Ref [Esimple]" + j;

						// desgranar tipo
						$$.type = ttypes.sub($1.type);
						//fprintf(stderr, "$1.type = %d ¦¦ $1.type.subType = %d\n", $1.type, $$.type);

						/*
						if( ttypes.t.at($$.type).array )
						{
							msgError(ERR::TOOFEW, &$5);
							exit(-1);
						}
						No, hay que comprobar esto despues de Ref as a whole, no aqui dentro, 
						porque esto se va a ejecutar varias veces. Siempre va a dar TOOFEW.
						*/

						$$.lex = tmp( $$.type, true, &yylval );

						//$$.cod += alloc( $$.lex, $$.type );

						//fprintf(stderr, "$$.lex = %s (%d)\n", $$.lex.c_str(), nextTemp-1);


						// Esimple operations (res está en lex)
						$$.cod += $4.cod;
						// Derreferenciamos el resultado de ESimple para poder usarlo como indice en getelementptr
						$$.cod += derref($4.lex, $4.lex, $$.type, &yylval);
						
						$$.cod += $$.lex + " = ";

						// getelementptr... Esimple + full_name
						$$.cod += getelementptr($1.type, $1.lex, $4.lex);

						//$$.cod += "2" + $1.cod + "\n";

						if( dbg_com )
							$$.cod += "; -  Ref -> Ref [Esimple]" + j;

						if( dbg_sem ) 
						{
							fprintf(stderr, "{Ref rec} : {type=%d | lex=%s} \n\"\n%s\n\"\n", $$.type, $$.lex.c_str(), $$.cod.c_str());
						}
					}
				;

%%

int yyerror(char *s)
{
	if (eof) 
	{
		msgError(ERR::EOF_, NULL);
	}
	else
	{  
		yylval.col = col - strlen(yytext);
		yylval.row = row;
		yylval.lex = strdup(yytext);
		msgError(ERR::SINT, &yylval);
	}
	return 0;
}

int main(int argc, char* argv[])
{
	FILE* fent;

	if( argc == 3 )
	{
		// 0 is '-'
		for( int i=1; i<strlen(argv[2]); i++ )
		{
				 if( argv[2][i] == 'l' ) 	dbg_lex = true;
			else if( argv[2][i] == 'm' ) 	dbg_sem = true;
			else if( argv[2][i] == 's' ) 	dbg_sym = true;
			else if( argv[2][i] == 't' ) 	dbg_typ = true;
			else if( argv[2][i] == 'c' ) 	dbg_com = true;
			
		}
	}

	if( argc == 2 || argc == 3 ) {

		fent = fopen(argv[1], "rt");
		if(fent)
		{
			yyin = fent;
			yyparse();
			fclose(fent);
		}
		else
			fprintf(stderr, "No puedo abrir el fichero\n");

	}

	else
		fprintf(stderr, "Uso: ejemplo <nombre de fichero> --opts(lms)\n");
}

