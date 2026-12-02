import { useEffect, useRef } from "react"
import { init, use as registerCharts, type EChartsCoreOption } from "echarts/core"
import { LineChart, BarChart } from "echarts/charts"
import {
  GridComponent,
  TooltipComponent,
  MarkLineComponent,
  LegendComponent,
  DataZoomComponent,
} from "echarts/components"
import { CanvasRenderer } from "echarts/renderers"
import { timeLabel } from "./api"

registerCharts([
  LineChart,
  BarChart,
  GridComponent,
  TooltipComponent,
  MarkLineComponent,
  LegendComponent,
  DataZoomComponent,
  CanvasRenderer,
])

export const chartColors = ["#6250db", "#16869e", "#d27933", "#bd486e", "#648036"]
export type Point = [number, number | null]
export type Series = { name: string; points: Point[]; type?: "line" | "bar"; dashed?: boolean; color?: string }
export type Marker = { at: number; label: string }
export type Range = { from: string; to: string }

type ChartProps = {
  series: Series[]
  unit: string
  label: string
  markers?: Marker[]
  range?: Range
  maximum?: number
  onSelect?: (at: number) => void
  onZoom?: (range: Range) => void
}

export function Chart({ series, unit, label, markers = [], range, maximum, onSelect, onZoom }: ChartProps) {
  const node = useRef<HTMLDivElement>(null)
  const chart = useRef<ReturnType<typeof init> | null>(null)
  const selectRef = useRef(onSelect)
  const zoomRef = useRef(onZoom)
  useEffect(() => {
    selectRef.current = onSelect
    zoomRef.current = onZoom
  }, [onSelect, onZoom])

  useEffect(() => {
    if (!node.current) return
    const instance = init(node.current, undefined, { renderer: "canvas" })
    chart.current = instance
    const observer = new ResizeObserver(() => instance.resize())
    observer.observe(node.current)
    instance.getZr().on("click", (event) => {
      const position = [event.offsetX, event.offsetY]
      if (!selectRef.current || !instance.containPixel({ gridIndex: 0 }, position)) return
      const value = instance.convertFromPixel({ xAxisIndex: 0 }, event.offsetX)
      if (typeof value === "number" && Number.isFinite(value)) selectRef.current(value)
    })
    instance.on("datazoom", (event) => {
      const data = event as {
        batch?: { startValue?: number; endValue?: number; start?: number; end?: number }[]
        start?: number
        end?: number
      }
      const zoom = data.batch?.[0] || data
      const axis = (instance.getOption().xAxis as { min?: number; max?: number }[])[0]
      if (!axis || typeof axis.min !== "number" || typeof axis.max !== "number") return
      const from = axis.min + ((zoom.start ?? 0) / 100) * (axis.max - axis.min)
      const to = axis.min + ((zoom.end ?? 100) / 100) * (axis.max - axis.min)
      if (to - from >= 60_000) zoomRef.current?.({ from: new Date(from).toISOString(), to: new Date(to).toISOString() })
    })
    return () => {
      observer.disconnect()
      instance.dispose()
      chart.current = null
    }
  }, [])

  useEffect(() => {
    const option: EChartsCoreOption = {
      animation: false,
      color: chartColors,
      grid: { left: 48, right: 12, top: 16, bottom: onZoom ? 39 : 27 },
      tooltip: {
        trigger: "axis",
        renderMode: "richText",
        confine: true,
        valueFormatter: (value: unknown) =>
          typeof value === "number"
            ? `${value.toLocaleString("en-US", { maximumFractionDigits: 2 })}${unit}`
            : "No data",
      },
      xAxis: {
        type: "time",
        min: range ? Date.parse(range.from) : undefined,
        max: range ? Date.parse(range.to) : undefined,
        boundaryGap: false,
        splitNumber: 5,
        axisLine: { lineStyle: { color: "#e1e6f0" } },
        axisTick: { show: false },
        axisLabel: { color: "#64728a", hideOverlap: true, formatter: (value: number) => timeLabel(value) },
      },
      yAxis: {
        type: "value",
        min: 0,
        max: maximum,
        splitNumber: 3,
        axisLabel: { color: "#64728a", formatter: `{value}${unit}` },
        splitLine: { lineStyle: { color: "#e8ecf3" } },
      },
      dataZoom: onZoom
        ? [
            {
              type: "slider",
              bottom: 1,
              height: 14,
              showDetail: false,
              showDataShadow: false,
              borderColor: "#e1e6f0",
              fillerColor: "rgba(98,80,219,.12)",
              filterMode: "none",
              brushSelect: true,
            },
          ]
        : [],
      series: series.map((item, index) => ({
        type: item.type || "line",
        id: item.name,
        name: item.name,
        data: item.points,
        connectNulls: false,
        showSymbol: item.points.filter((point) => point[1] !== null).length === 1,
        symbolSize: 8,
        lineStyle: { width: 2, type: item.dashed ? "dashed" : "solid", color: item.color },
        itemStyle: { borderRadius: [3, 3, 0, 0], color: item.color },
        areaStyle: index === 0 && series.length === 1 && item.type !== "bar" ? { opacity: 0.075 } : undefined,
        markLine:
          index === 0 && markers.length
            ? {
                symbol: "none",
                silent: true,
                label: { show: false },
                lineStyle: { color: "#8791a6", type: "dashed" },
                data: markers.map((marker) => ({ xAxis: marker.at, name: marker.label })),
              }
            : undefined,
      })),
    }
    chart.current?.setOption(option, { notMerge: true })
  }, [series, unit, markers, range, maximum, onZoom])

  return <div className="chart" role="img" aria-label={label} ref={node} />
}
