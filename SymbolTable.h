#pragma once

#include <unordered_set>
#include <vector>
#include <functional>
#include <iostream>
using namespace std;

class Symbol;
class SymbolTable;
class Registry;
namespace std { template<> struct hash<Symbol>; }


class Symbol
{
	friend bool operator==(const Symbol&, const Symbol&);
	friend class SymbolTable;
	friend struct hash<Symbol>;

	public:
		string name;
		string trans;
		unsigned type;
		//unsigned addr;
		unsigned size;
				
		Symbol( string n, string nn, unsigned ty, /*unsigned at,*/ unsigned sz ): name(n), trans(nn), type(ty), /*addr(at),*/ size(sz) {} 
		string str() const;
};


namespace std {
	template<> 	
		struct hash<Symbol> 
		{
			size_t operator()(Symbol const& s) const noexcept 
			{
				return hash<string>{}(s.name);
			}
		};
}

class SymbolTable 
{
	private:
		unsigned free_space; 
		unordered_set<Symbol> scope_syms;

	public:
		SymbolTable* parent; 
		SymbolTable(const unsigned free_space);
		SymbolTable(SymbolTable* parent);
		SymbolTable& operator=(const SymbolTable& s);

		bool space_for(const Symbol) const;
		// decreases freeSpace
		bool set(const Symbol);
		const Symbol* get(const string);
		string str() const;
};

struct Register
{
	unsigned type;
	unsigned size;
	bool pointer; 
};

class Registry
{
	private:
		// Always starts at 1, increases 1 by 1, independent of symbol size
		unsigned next_tmp;
		// starts at the total capacity left, is reduced with each new symbol's size
		unsigned free_space;
		vector<Register> scope_temps;

	public:
		const Registry* parent;

		Registry(const unsigned free_space);
		Registry(const Registry* parent);
		Registry& operator=(const Registry& s);
		// decreases freeSpace
		string new_tmp(const Register);
		bool space_for(const Register) const;
		bool is_pointer(const unsigned type) const;
		unsigned type(const unsigned id) const;
};


