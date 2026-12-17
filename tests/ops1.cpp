#include <stdio.h>

int main()
{
	int a;
	float b;

	printf( "2 + 2 = %d\n", 2+2 );

	b = 2.0;
	printf( "2 + (b) 2.0 = %f\n", 2+b );

	printf( "(a) + false = %d\n", a+false );
	printf( "(b) + true = %f\n", b+true );

	a = 1;
	b = 5.0;

	printf("(a) %d + (b) %f = ", a, b);

	b = a + b;

	printf("(b) %f\n", b);

	printf( "true * true = %d\n", true*true );
	printf( "true * false = %d\n", true*false );
	
	b = true * 0;

	printf( "true * 0 = (b) %f\n", b );


}
