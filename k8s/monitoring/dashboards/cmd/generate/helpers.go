package main

import (
	"github.com/grafana/grafana-foundation-sdk/go/common"
	"github.com/grafana/grafana-foundation-sdk/go/dashboardv2"
	"github.com/grafana/grafana-foundation-sdk/go/loki"
	"github.com/grafana/grafana-foundation-sdk/go/prometheus"
)

// Shared fragment factories return fresh builders to avoid mutable state aliasing.

func queryDatasource(name string) *dashboardv2.Dashboardv2DataQueryKindDatasourceBuilder {
	return dashboardv2.NewDashboardv2DataQueryKindDatasourceBuilder().Name("$" + name)
}

func promQuery() *prometheus.QueryV2Builder {
	return prometheus.NewQueryV2Builder().Datasource(queryDatasource("datasource"))
}

func lokiQuery() *loki.QueryV2Builder {
	return loki.NewQueryV2Builder().Datasource(queryDatasource("datasource"))
}

func statGrid(columns float64) *dashboardv2.AutoGridBuilder {
	return dashboardv2.AutoGrid().
		MaxColumnCount(columns).
		ColumnWidthMode(dashboardv2.AutoGridLayoutSpecColumnWidthModeNarrow).
		RowHeightMode(dashboardv2.AutoGridLayoutSpecRowHeightModeShort)
}

func chartGrid() *dashboardv2.AutoGridBuilder {
	return dashboardv2.AutoGrid().
		MaxColumnCount(2).
		ColumnWidthMode(dashboardv2.AutoGridLayoutSpecColumnWidthModeStandard).
		RowHeightMode(dashboardv2.AutoGridLayoutSpecRowHeightModeStandard)
}

func wideGrid(height dashboardv2.AutoGridLayoutSpecRowHeightMode) *dashboardv2.AutoGridBuilder {
	return dashboardv2.AutoGrid().
		MaxColumnCount(1).
		ColumnWidthMode(dashboardv2.AutoGridLayoutSpecColumnWidthModeStandard).
		RowHeightMode(height)
}

func promDatasourceVariable() *dashboardv2.DatasourceVariableBuilder {
	return dashboardv2.NewDatasourceVariableBuilder("datasource").
		Label("Datasource").
		PluginId("prometheus")
}

func lokiDatasourceVariable() *dashboardv2.DatasourceVariableBuilder {
	return dashboardv2.NewDatasourceVariableBuilder("datasource").
		Label("Datasource").
		PluginId("loki")
}

// promVariableQuery is a Prometheus label_values-style variable query. The SDK
// has no builder for the Prometheus variable-query shape.
type promVariableQuery string

func (q promVariableQuery) Build() (dashboardv2.DataQueryKind, error) {
	return dashboardv2.DataQueryKind{
		Kind: "DataQuery", Group: "prometheus", Version: "v0",
		Datasource: &dashboardv2.Dashboardv2DataQueryKindDatasource{Name: new("$datasource")},
		Spec: map[string]any{
			"qryType": 1,
			"query":   string(q),
			"refId":   "PrometheusVariableQueryEditor-VariableQuery",
		},
	}, nil
}

func defaultTooltip() *common.VizTooltipOptionsBuilder {
	return common.NewVizTooltipOptionsBuilder().Mode(common.TooltipDisplayModeMulti)
}

func defaultLegend() *common.VizLegendOptionsBuilder {
	return common.NewVizLegendOptionsBuilder().
		ShowLegend(true).
		DisplayMode(common.LegendDisplayModeList).
		Placement(common.LegendPlacementBottom)
}

func issueThresholds() *dashboardv2.ThresholdsConfigBuilder {
	return dashboardv2.NewThresholdsConfigBuilder().
		Mode(dashboardv2.ThresholdsModeAbsolute).
		Steps([]dashboardv2.Threshold{
			{Value: nil, Color: "green"},
			{Value: new(float64(1)), Color: "red"},
		})
}

// watchdogAwareFiringAlertThresholds allows the expected Watchdog alert.
func watchdogAwareFiringAlertThresholds() *dashboardv2.ThresholdsConfigBuilder {
	return dashboardv2.NewThresholdsConfigBuilder().
		Mode(dashboardv2.ThresholdsModeAbsolute).
		Steps([]dashboardv2.Threshold{
			{Value: nil, Color: "green"},
			{Value: new(float64(2)), Color: "red"},
		})
}

// measurementThresholds prevents Grafana's implicit 80% threshold on neutral values.
func measurementThresholds() *dashboardv2.ThresholdsConfigBuilder {
	return dashboardv2.NewThresholdsConfigBuilder().
		Mode(dashboardv2.ThresholdsModeAbsolute).
		Steps([]dashboardv2.Threshold{
			{Value: nil, Color: "blue"},
		})
}

func capacityThresholds() *dashboardv2.ThresholdsConfigBuilder {
	return dashboardv2.NewThresholdsConfigBuilder().
		Mode(dashboardv2.ThresholdsModeAbsolute).
		Steps([]dashboardv2.Threshold{
			{Value: nil, Color: "green"},
			{Value: new(float64(80)), Color: "yellow"},
			{Value: new(float64(90)), Color: "red"},
		})
}

func timeToFullThresholds() *dashboardv2.ThresholdsConfigBuilder {
	return dashboardv2.NewThresholdsConfigBuilder().
		Mode(dashboardv2.ThresholdsModeAbsolute).
		Steps([]dashboardv2.Threshold{
			{Value: nil, Color: "red"},
			{Value: new(float64(30)), Color: "yellow"},
			{Value: new(float64(90)), Color: "green"},
		})
}

// zeroLineThresholds draws zero on bidirectional I/O panels.
func zeroLineThresholds() *dashboardv2.ThresholdsConfigBuilder {
	return dashboardv2.NewThresholdsConfigBuilder().
		Mode(dashboardv2.ThresholdsModeAbsolute).
		Steps([]dashboardv2.Threshold{
			{Value: nil, Color: "transparent"},
			{Value: new(float64(0)), Color: "white"},
		})
}

func zeroLineStyle() *common.GraphThresholdsStyleConfigBuilder {
	return common.NewGraphThresholdsStyleConfigBuilder().
		Mode(common.GraphThresholdsStyleModeLine)
}

// Loki's variable editor reads string queries through Grafana's legacy wrapper.
type lokiVariableQuery string

func (q lokiVariableQuery) Build() (dashboardv2.DataQueryKind, error) {
	return dashboardv2.DataQueryKind{
		Kind: "DataQuery", Group: "loki", Version: "v0",
		Datasource: &dashboardv2.Dashboardv2DataQueryKindDatasource{Name: new("$datasource")},
		Spec:       map[string]any{"__legacyStringValue": string(q)},
	}, nil
}
