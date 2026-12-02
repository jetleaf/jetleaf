/** Lightweight line-based string builder used by the code generator. */
export default class StringBuffer {
    private parts: string[] = [];

    /** Appends a new line (optionally with content). */
    writeln(line: string = '') {
        this.parts.push(line);
    }

    /** Appends content to the current line. */
    write(line: string) {
        if (this.parts.length === 0) {
            this.parts.push(line);
        } else {
            this.parts[this.parts.length - 1] += line;
        }
    }

    /** Joins all lines with a newline. */
    toString() {
        return this.parts.join('\n');
    }
}
