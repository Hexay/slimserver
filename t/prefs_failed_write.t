#!/usr/bin/perl

# A preferences file must survive a failed save, eg. on a full disk.
# Run from the server directory: perl t/prefs_failed_write.t

use strict;
use warnings;

use FindBin qw($Bin);
use File::Temp qw(tempdir);
use Test::More;

BEGIN { chdir "$Bin/.." or die "chdir: $!" }
use lib '.';
BEGIN { push @INC, 'CPAN' }

my @errors;

BEGIN {
	no strict 'refs';
	*{"main::$_"} = sub () { 0 } foreach qw(DEBUGLOG INFOLOG ISWINDOWS SCANNER);

	$INC{"Slim/Utils/$_.pm"} = 1 foreach qw(OSDetect Unicode Timers Log);
	*Slim::Utils::Timers::killTimers = sub {};
	*Slim::Utils::Timers::setTimer = sub {};

	package Slim::Utils::Log;
	sub import {
		my $caller = caller;
		*{$caller . '::logger'} = sub { bless {}, 'Slim::Utils::Log' };
		# dies like the real one if the log can't be written either
		*{$caller . '::logError'} = sub { push @errors, "@_"; die "Cannot write to log\n" };
	}
}

use Slim::Utils::Prefs::Namespace;

plan skip_all => 'needs /dev/full' unless -c '/dev/full';

my $dir = tempdir(CLEANUP => 1);

# a short file fails when it's closed, a long one while it's written
foreach my $size (10, 100_000) {
	my $prefs = Slim::Utils::Prefs::Namespace->new("test$size", $dir);
	my $file = "$dir/test$size.prefs";

	$prefs->{prefs}->{name} = 'a' x $size;
	$prefs->save;
	$prefs->savenow;
	is($prefs->_load->{name}, 'a' x $size, "$size characters: saved");

	@errors = ();
	symlink('/dev/full', "$file.tmp") or die "symlink: $!";
	$prefs->{prefs}->{name} = 'b' x $size;
	$prefs->save;
	$prefs->savenow;
	ok(!-l $file && $prefs->_load->{name} eq 'a' x $size, 'failed save keeps the old file');
	like("@errors", qr/can't save \Q$file\E: \w+/, 'failed save is logged');
	ok(!-l "$file.tmp", 'temporary file is removed');

	$prefs->save;
	$prefs->savenow;
	is($prefs->_load->{name}, 'b' x $size, 'next save works again');
}

done_testing();
