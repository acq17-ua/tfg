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

const unsigned INT   = 0;
const unsigned FLOAT = 1;
const unsigned BOOL = 2;
const unsigned CHAR = 3;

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
