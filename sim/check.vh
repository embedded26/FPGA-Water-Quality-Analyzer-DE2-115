// Shared helpers for the self-checking testbenches.
integer errors = 0;
integer checks = 0;

task check(input ok, input [8*64-1:0] what);
    begin
        checks = checks + 1;
        if (ok !== 1'b1) begin
            errors = errors + 1;
            $display("  FAIL at %0t: %0s", $time, what);
        end
    end
endtask

// $fatal makes the simulator exit with an error code, so make and CI notice.
task finish_test(input [8*32-1:0] name);
    begin
        if (errors == 0) begin
            $display("PASS %0s (%0d checks)", name, checks);
            $finish;
        end else begin
            $display("FAIL %0s (%0d of %0d checks failed)", name, errors, checks);
            $fatal(1);
        end
    end
endtask
