# name json
v/bin/python r.py "$2" $PWD/$1.png >/dev/null 2>$1.err || tail -3 $1.err
