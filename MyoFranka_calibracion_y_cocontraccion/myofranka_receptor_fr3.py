#!/usr/bin/env python3
"""Compatibility entry point for the packaged MyoFranka cycle gate."""

import os
import sys


def main():
    command = [
        'ros2',
        'run',
        'fr3_pick_and_place',
        'myofranka_receptor_fr3.py',
        *sys.argv[1:],
    ]
    os.execvp(command[0], command)


if __name__ == '__main__':
    main()
