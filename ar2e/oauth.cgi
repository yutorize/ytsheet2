#!/usr/bin/perl

use strict;
use utf8;
use CGI::Carp qw(fatalsToBrowser);

our $core_dir = '../_core';
use lib '../_core/module';

require $core_dir.'/lib/ar2e/config-default.pl';
require $core_dir.'/lib/config.pl';
require $core_dir.'/lib/subroutine.pl';
require $core_dir.'/lib/oauth.pl';

runOAuthLogin();
