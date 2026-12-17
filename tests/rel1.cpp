#include <stdio.h>

int main()
{
	int a;
	float b;
	bool c;

	a = 1;
	b = 2.0;

	c = a == b;
	printf( "%d == %f: %d\n", a, b, c );
	c = a != b;
	printf( "%d != %f: %d\n", a, b, c );
	c = a < b;
	printf( "%d < %f: %d\n", a, b, c );
	c = a > b;
	printf( "%d > %f: %d\n", a, b, c );
	c = a <= b;
	printf( "%d <= %f: %d\n", a, b, c );
	c = a >= b;
	printf( "%d >= %f: %d\n", a, b, c );


	c = b == a;
	printf( "%f == %d: %d\n", b, a, c );
	c = b != a;
	printf( "%f != %d: %d\n", b, a, c );
	c = b < a;
	printf( "%f < %d: %d\n", b, a, c );
	c = b > a;
	printf( "%f > %d: %d\n", b, a, c );
	c = b <= a;
	printf( "%f <= %d: %d\n", b, a, c );
	c = b >= a;
	printf( "%f >= %d: %d\n", b, a, c );

}
