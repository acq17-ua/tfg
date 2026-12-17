#include "TypeTable.h"

extern bool dbg_typ;

TypeTable::TypeTable()
{
	// boolean
	this->t.push_back( TType{false, 1, 0, "i1"} ); // LLVM doesnt have boolean type, 
													// but its good to know when an int 
													// will or won't be greater than 1
													// for casts. Because C does have bool type.

	// int
	this->t.push_back( TType{false, 4, 1, "i32"} );
	// float
	this->t.push_back( TType{false, 4, 2, "float"} );

	// char
	this->t.push_back( TType{false, 1, 3, "i8"} ); // LLVM doesnt have char type

	// double (para cast, para printf)
	this->t.push_back( TType{false, 8, 4, "double"} ); // printf is a little bitch
}

unsigned TypeTable::create(const unsigned dim, const unsigned subType)
{
	string signature = "[" + to_string(dim) + " x " + this->t.at(subType).signature + "]";
	unsigned size = dim * this->t.at(subType).size;	

	TType newtype{true, size, subType, signature};
	this->t.push_back(newtype);
	return this->t.size()-1;
}

unsigned TypeTable::sub(const unsigned type) const
{
	return this->t.at(type).subType;
}

string TypeTable::signature(const unsigned type, const bool pointer) const
{
	if(pointer)
		return this->t.at(type).signature + "*";
		
	return this->t.at(type).signature;
}

/*
bool TypeTable::addSignature(const unsigned id, const string sign)
{
	if(dbg_typ)
		fprintf(stderr, "Adding signature \"%s\" for type %d\n", sign.c_str(), id);

	if( id >= this->t.size() )
		return false;

	this->t.at(id).signature = string(sign);
	return true;
}
*/


const string TypeTable::str() const
{
	string s = "";
	s += "Type id \t Subtype \t Size \t\t Signature\n";
	s += "================================================================================\n\n";

	for( int i=0; i<this->t.size(); i++ )
	{
		s += to_string(i) + "\t\t";
		s += to_string(this->t.at(i).subType) + "\t\t";
		s += to_string(this->t.at(i).size) + "\t\t";
		s += this->t.at(i).signature + "\n";
	}
	//fprintf(stderr,">>>>>\n%s\n", s.c_str());
	return s;
}
