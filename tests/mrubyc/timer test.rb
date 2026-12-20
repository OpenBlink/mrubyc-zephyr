sleep_ms 20
$float_result = 1.5 + 1.75
$intmin_result = -2147483648

values = [6, 7]
case values
in [left, right]
  $timer_result = left * right
end

values = [6, 7, 8]
raise "Unexpected Array slice" unless values[1..2] == [7, 8]

options = { width: 6, height: 7 }
case options
in { width:, height: }
  raise "Unexpected Hash pattern values" unless width * height == 42
else
  raise "Hash pattern did not match"
end

raise "Unexpected stored value" unless options.fetch(:width, 0) == 6
raise "Unexpected default" unless options.fetch(:depth, 1) == 1

def trace_inner
  raise RuntimeError, "exception trace check"
end

def trace_outer
  trace_inner
end

begin
  trace_outer
rescue RuntimeError => error
  $trace_result = error
end
