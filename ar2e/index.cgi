#!/usr/bin/perl
####################################
##      ゆとシートⅡ for AR2E     ##
##          by ゆとらいず工房     ##
##      https://yutorize.work     ##
####################################
use strict;
#use warnings;
use utf8;
use open ":utf8";
binmode STDOUT, ':utf8';
use CGI::Carp qw(fatalsToBrowser);
use CGI qw/:all/;
use Fcntl;

### 設定読込 #########################################################################################
our $core_dir = '../_core';
use lib '../_core/module';

require $core_dir.'/lib/ar2e/config-default.pl';
require $core_dir.'/lib/config.pl';
require $core_dir.'/lib/subroutine.pl';
require $core_dir.'/lib/ar2e/subroutine-ar2e.pl';

require $core_dir.'/lib/junction.pl';

exit;