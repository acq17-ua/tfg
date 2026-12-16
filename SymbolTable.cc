#include "SymbolTable.h"

/**********************
 *  Symbol
 * *******************/

string Symbol::str() const 
{
	string s = "";
	s = "\"" + this->name + "\"" + "\t\t"
	  + "\"" + this->trans + "\"" + "\t\t"
	  + "\"" + to_string(this->type) + "\"" + "\t\t"
	  //+ "\"" + to_string(this->addr) + "\"" + "\t\t"
	  + "\"" + to_string(this->size) + "\"" + "\t\t";

	return s;
}

bool operator==(const Symbol& l, const Symbol& r)
{
	return 	(l.name == r.name); 
}

/**********************
 *  SymbolTable
 * *******************/

SymbolTable::SymbolTable(const unsigned free_space)
{
	this->parent = nullptr;
	this->free_space = free_space;
}

SymbolTable::SymbolTable(SymbolTable* parent)
{
	this->parent = parent;
	this->free_space = this->parent->free_space;
}

SymbolTable& SymbolTable::operator=(const SymbolTable& s) 
{
	if( this != &s ) {
		
		this->scope_syms = s.scope_syms;
		this->parent = s.parent;
		this->free_space = s.free_space;
		//this->start_addr = s.start_addr;
	}
	return *this;
}

bool SymbolTable::space_for(const Symbol s) const
{
	return (this->free_space >= s.size );
}

bool SymbolTable::set(const Symbol s)
{
	if( this->scope_syms.count(s) )
		return false;

	this->scope_syms.insert(s);
	this->free_space -= s.size;

	return true;
}

const Symbol* SymbolTable::get(const string q) 
{
	const Symbol s(q, "", 0, /*0,*/ 0);

	SymbolTable* it = this;
	unordered_set<Symbol>::iterator found;

	found = this->scope_syms.find(s);
	if( found != this->scope_syms.end() )
		return &(*found);

	while( it )
	{
		found = it->scope_syms.find(s);

		if( found != it->scope_syms.end() )
			return &(*found);

		it = it->parent;
	}
	return nullptr;
}

string SymbolTable::str() const
{
	string s = "";
	s += "Name \t\t Full-name \t\t Type id\n"/* \t\t Addr \t\t Size\n"*/;
	s += "================================================================================\n\n";

	for( const auto& y : this->scope_syms )
	{
		s += y.str();
	}
	return s;
}

/**********************
 *  Registry
 * *******************/

Registry::Registry(const unsigned free_space)
{
	this->parent = nullptr;
	this->free_space = free_space;
	this->next_tmp = 1;
}

Registry::Registry(const Registry* parent)
{
	this->parent = parent;
	this->next_tmp = 1;
	this->free_space = this->parent->free_space;
	Register init = {0,0,false};
	this->scope_temps.push_back(init);
}

Registry& Registry::operator=(const Registry& r) 
{
	if( this != &r ) {
		
		this->scope_temps = r.scope_temps;
		this->parent = r.parent;
		this->next_tmp = r.next_tmp;
		this->free_space = r.free_space;
		//this->start_addr = s.start_addr;
	}
	return *this;
}

string Registry::new_tmp(const Register r)
{
	string fullname = "%";

	//this->scope_syms.insert(s);
	this->free_space -= r.size;
	this->scope_temps.push_back(r);

	//printf("Gave away a new temp! #%d\n", next_tmp);

	fullname += to_string(this->next_tmp++);
	return fullname;
}

bool Registry::space_for(const Register r) const
{
	return ( this->free_space >= r.size );
}

int Registry::type(const string id) const
{
	if( id[1] < '0' || id[1] > '9' )
		return -1;

	unsigned numeric_id = stoi(id.substr(1));
	return this->scope_temps[numeric_id].type;
}

bool Registry::is_pointer(const string id) const
{
	if( id[1] < '0' || id[1] > '9' )
		return true;

	unsigned numeric_id = stoi(id.substr(1));

	return this->scope_temps[numeric_id].pointer;
}
