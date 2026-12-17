#pragma once

#include <string>
#include <vector>
#include <iostream>
using namespace std;

struct TType {
	const bool array;
	const unsigned size;
	const unsigned subType;
	string signature;
};

const unsigned BOOL   = 0;
const unsigned INT    = 1;
const unsigned FLOAT  = 2;
const unsigned CHAR   = 3;
const unsigned DOUBLE = 4;


class TypeTable {


	public:
		vector<TType> t;

		TypeTable();
		unsigned create(const unsigned dim, const unsigned sub);
		string signature(const unsigned type, const bool pointer=false) const;
		unsigned sub(const unsigned type) const;
		//bool addSignature(const unsigned id, const string sign);
		const string str() const;
};
