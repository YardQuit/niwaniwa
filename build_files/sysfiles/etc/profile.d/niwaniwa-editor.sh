## Tuatara is the editor for programs that ask EDITOR or VISUAL: in the
## terminal it edits there, and without one it opens a window. A value set
## earlier is kept.
[ -n "${EDITOR}" ] || export EDITOR=/usr/bin/tuatara
[ -n "${VISUAL}" ] || export VISUAL=/usr/bin/tuatara
