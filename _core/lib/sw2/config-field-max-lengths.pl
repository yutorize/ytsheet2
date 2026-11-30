use strict;

package set;

our %fieldMaxLengths;
$fieldMaxLengths{a} = {
  magicClass => { max => 26, category => 'magic' },
  magicLevel => { max =>  6, category => 'magic', recordKey => 'magic' },
  godClass   => { max =>  4, category => 'god' },
  godRank    => { max =>  3, category => 'god' },
  godArea    => { max => 30, category => 'god' },
  schoolArea => { max => 30, category => 'school' },
};

1;
